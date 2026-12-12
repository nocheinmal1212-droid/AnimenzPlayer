import Combine
import CryptoKit
import Darwin
import Foundation
import Network
import Security
import dnssd

enum TransferNetworkState: Equatable {
    case idle
    case starting
    case ready
    case permissionDenied
    case unavailable

    fileprivate init(error: NWError) {
        if case .dns(let code) = error, code == kDNSServiceErr_PolicyDenied {
            self = .permissionDenied
        } else {
            self = .unavailable
        }
    }
}

struct TransferPeer: Identifiable {
    let endpoint: NWEndpoint
    let name: String

    var id: NWEndpoint { endpoint }
}

nonisolated enum TransferReply: Sendable {
    case message(Data)
    /// The exchange takes ownership of the open file handle.
    case file(FileHandle, byteCount: UInt64)
}

@MainActor
final class TransferDiscovery: ObservableObject {
    @Published private(set) var peers: [TransferPeer] = []
    @Published private(set) var state: TransferNetworkState = .idle

    private var browser: NWBrowser?

    deinit { browser?.cancel() }

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjour(type: TransferConnection.serviceType, domain: nil), using: .tcp)
        self.browser = browser
        state = .starting
        browser.stateUpdateHandler = { [weak self, weak browser] update in
            MainActor.assumeIsolated {
                guard let self, let browser, self.browser === browser else { return }
                switch update {
                case .setup: break
                case .ready: self.state = .ready
                case .waiting(let error):
                    self.peers = []
                    self.state = TransferNetworkState(error: error)
                case .failed(let error):
                    self.stopBrowsing()
                    self.state = TransferNetworkState(error: error)
                case .cancelled:
                    self.stopBrowsing()
                    self.state = .idle
                @unknown default: break
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self, weak browser] results, _ in
            MainActor.assumeIsolated {
                guard let self, let browser, self.browser === browser, [.starting, .ready].contains(self.state) else { return }
                self.peers = Set(results.map(\.endpoint)).compactMap { endpoint in
                    guard case .service(let name, _, _, _) = endpoint else { return nil }
                    return TransferPeer(endpoint: endpoint, name: name)
                }.sorted { ($0.name, $0.endpoint.debugDescription) < ($1.name, $1.endpoint.debugDescription) }
            }
        }
        browser.start(queue: .main)
    }

    func stop() {
        stopBrowsing()
        state = .idle
    }

    private func stopBrowsing() {
        let previous = browser
        browser = nil
        previous?.cancel()
        peers = []
    }
}

#if os(macOS)
@MainActor
final class TransferListener: ObservableObject {
    @Published private(set) var state: TransferNetworkState = .idle

    private static let maximumConnections = 8
    private var listener: NWListener?
    private var active: [ObjectIdentifier: TransferExchange] = [:]
    private var respond: (@MainActor (Data) async -> TransferReply)?

    isolated deinit { stopListening() }

    func start(identity: SecIdentity, serviceName: String, respond: @escaping @MainActor (Data) async -> TransferReply) throws {
        stop()
        do {
            guard let localIdentity = sec_identity_create(identity) else { throw TransferConnection.Failure.invalidIdentity }
            let tls = TransferConnection.tlsOptions()
            sec_protocol_options_set_local_identity(tls.securityProtocolOptions, localIdentity)
            let listener = try NWListener(using: NWParameters(tls: tls, tcp: NWProtocolTCP.Options()))
            listener.service = NWListener.Service(name: serviceName, type: TransferConnection.serviceType)
            self.listener = listener
            self.respond = respond
            state = .starting
            listener.stateUpdateHandler = { [weak self, weak listener] update in
                MainActor.assumeIsolated {
                    guard let self, let listener, self.listener === listener else { return }
                    switch update {
                    case .setup: break
                    case .ready: self.state = .ready
                    case .waiting(let error): self.state = TransferNetworkState(error: error)
                    case .failed(let error):
                        self.stopListening()
                        self.state = TransferNetworkState(error: error)
                    case .cancelled:
                        self.stopListening()
                        self.state = .idle
                    @unknown default: break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self, weak listener] connection in
                MainActor.assumeIsolated {
                    guard let self, let listener, self.listener === listener else {
                        connection.cancel()
                        return
                    }
                    self.accept(connection)
                }
            }
            listener.start(queue: .main)
        } catch {
            state = (error as? NWError).map(TransferNetworkState.init(error:)) ?? .unavailable
            throw error
        }
    }

    func stop() {
        stopListening()
        state = .idle
    }

    private func accept(_ connection: NWConnection) {
        guard active.count < Self.maximumConnections, let respond else {
            connection.cancel()
            return
        }
        let exchange = TransferExchange(connection: connection, role: .server(respond))
        let id = ObjectIdentifier(exchange)
        active[id] = exchange
        exchange.start { [weak self] _ in self?.active[id] = nil }
    }

    private func stopListening() {
        let previous = listener
        listener = nil
        respond = nil
        previous?.cancel()
        let exchanges = active.values
        active.removeAll()
        for exchange in exchanges { exchange.cancel() }
    }
}
#endif

@MainActor
enum TransferConnection {
    fileprivate static let serviceType = "_animenz-pair._tcp"

    enum Failure: Error, Equatable {
        case invalidIdentity
        case invalidFingerprint
        case invalidFrame
        case invalidFileLength
        case invalidDestination
        case downloadRejected(Data)
        case timedOut
    }

    static func request(_ data: Data, endpoint: NWEndpoint, fingerprint: Data) async throws -> Data {
        try Task.checkCancellation()
        let frame = try TransferFrame.encode(data)
        let connection = try pinnedConnection(endpoint: endpoint, fingerprint: fingerprint)
        return try await perform(TransferExchange(connection: connection, role: .client(frame, download: nil)))
    }

    static func download(_ data: Data, endpoint: NWEndpoint, fingerprint: Data, to destination: URL, byteCount: UInt64) async throws {
        try Task.checkCancellation()
        guard TransferFileFrame.isValid(byteCount) else { throw Failure.invalidFileLength }
        let frame = try TransferFrame.encode(data)
        let connection = try pinnedConnection(endpoint: endpoint, fingerprint: fingerprint)
        let download = TransferExchange.Download(destination: destination, byteCount: byteCount)
        _ = try await perform(TransferExchange(connection: connection, role: .client(frame, download: download)))
    }

    private static func pinnedConnection(endpoint: NWEndpoint, fingerprint: Data) throws -> NWConnection {
        guard fingerprint.count == SHA256.Digest.byteCount else { throw Failure.invalidFingerprint }
        let tls = tlsOptions()
        sec_protocol_options_set_peer_authentication_required(tls.securityProtocolOptions, true)
        sec_protocol_options_set_verify_block(
            tls.securityProtocolOptions,
            { _, trust, complete in
                let trust = sec_trust_copy_ref(trust).takeRetainedValue()
                guard SecTrustSetNetworkFetchAllowed(trust, false) == errSecSuccess,
                    let leaf = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first
                else {
                    complete(false)
                    return
                }
                // The out-of-band fingerprint authenticates the self-signed Mac certificate.
                let certificate = SecCertificateCopyData(leaf) as Data
                complete(Data(SHA256.hash(data: certificate)) == fingerprint)
            },
            .main
        )
        return NWConnection(to: endpoint, using: NWParameters(tls: tls, tcp: NWProtocolTCP.Options()))
    }

    private static func perform(_ exchange: TransferExchange) async throws -> Data {
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                exchange.start { continuation.resume(with: $0) }
            }
        } onCancel: {
            Task { @MainActor in exchange.cancel() }
        }
    }

    fileprivate static func tlsOptions() -> NWProtocolTLS.Options {
        let tls = NWProtocolTLS.Options()
        let options = tls.securityProtocolOptions
        sec_protocol_options_set_min_tls_protocol_version(options, .TLSv13)
        // Require a fresh authenticated handshake before carrying each request.
        sec_protocol_options_set_tls_resumption_enabled(options, false)
        sec_protocol_options_set_tls_tickets_enabled(options, false)
        return tls
    }
}

nonisolated enum TransferFrame {
    static let maximumPayload = 4096
    static let headerSize = MemoryLayout<UInt32>.size

    static func encode(_ payload: Data) throws -> Data {
        guard (1...maximumPayload).contains(payload.count) else { throw TransferConnection.Failure.invalidFrame }
        let size = UInt32(payload.count).bigEndian
        var frame = withUnsafeBytes(of: size) { Data($0) }
        frame.append(payload)
        return frame
    }

    static func payloadLength(_ header: Data) throws -> Int {
        guard header.count == headerSize else { throw TransferConnection.Failure.invalidFrame }
        let size = header.withUnsafeBytes { Int(UInt32(bigEndian: $0.loadUnaligned(as: UInt32.self))) }
        guard (1...maximumPayload).contains(size) else { throw TransferConnection.Failure.invalidFrame }
        return size
    }
}

enum TransferFileFrame {
    // Reserved because framed messages can never use this length.
    static let marker = Data([255, 255, 255, 255])
    static let lengthSize = MemoryLayout<UInt64>.size

    static func isValid(_ byteCount: UInt64) -> Bool {
        byteCount > 0 && byteCount <= UInt64(Int64.max)
    }

    static func encode(_ byteCount: UInt64) throws -> Data {
        guard isValid(byteCount) else { throw TransferConnection.Failure.invalidFileLength }
        return marker + withUnsafeBytes(of: byteCount.bigEndian) { Data($0) }
    }

    static func validate(_ length: Data, matches byteCount: UInt64) throws {
        guard length.count == lengthSize, isValid(byteCount),
            length.withUnsafeBytes({ UInt64(bigEndian: $0.loadUnaligned(as: UInt64.self)) }) == byteCount
        else { throw TransferConnection.Failure.invalidFileLength }
    }
}

/// Exclusive creation and cleanup stay relative to the opened staging directory.
@MainActor
final class TransferOutput {
    let file: FileHandle
    private var directory: Int32?
    private let name: String

    init(destination: URL) throws {
        let name = destination.lastPathComponent
        guard destination.isFileURL, destination.path == destination.standardizedFileURL.path,
            !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.utf8.contains(0)
        else { throw TransferConnection.Failure.invalidDestination }

        let directory = open(destination.deletingLastPathComponent().path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard directory >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let descriptor = openat(directory, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            let error = POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            Darwin.close(directory)
            throw error
        }
        self.directory = directory
        self.name = name
        file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
    }

    isolated deinit { try? close(keep: false) }

    func close(keep: Bool) throws {
        guard let directory else { return }
        self.directory = nil
        defer { Darwin.close(directory) }
        do {
            try file.close()
        } catch {
            unlinkat(directory, name, 0)
            throw error
        }
        if !keep { unlinkat(directory, name, 0) }
    }
}

/// One request and one reply per connection. Each bounded step refreshes the inactivity deadline.
@MainActor
private final class TransferExchange {
    struct Download {
        let destination: URL
        let byteCount: UInt64
    }

    enum Role {
        case client(Data, download: Download?)
        case server(@MainActor (Data) async -> TransferReply)
    }

    private enum Stream {
        case source(FileHandle)
        case output(TransferOutput)
    }

    private static let chunkSize: UInt64 = 64 * 1024
    private let connection: NWConnection
    private let role: Role
    private var completion: ((Result<Data, Error>) -> Void)?
    private var deadline: Task<Void, Never>?
    private var resolution: Task<Void, Never>?
    private var stream: Stream?
    private var ready = false

    init(connection: NWConnection, role: Role) {
        self.connection = connection
        self.role = role
    }

    func start(completion: @escaping (Result<Data, Error>) -> Void) {
        self.completion = completion
        refreshDeadline()
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.handle(state) }
        }
        connection.start(queue: .main)
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func refreshDeadline() {
        deadline?.cancel()
        deadline = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(10))
                try Task.checkCancellation()
                self?.finish(.failure(TransferConnection.Failure.timedOut))
            } catch {}
        }
    }

    private func handle(_ state: NWConnection.State) {
        guard completion != nil else { return }
        switch state {
        case .ready:
            guard !ready else { return }
            ready = true
            refreshDeadline()
            switch role {
            case .client(let frame, _): send(frame) { [weak self] in self?.receiveFrame() }
            case .server: receiveFrame()
            }
        case .waiting(let error), .failed(let error): finish(.failure(error))
        case .cancelled: cancel()
        case .setup, .preparing: break
        @unknown default: break
        }
    }

    private func send(_ frame: Data, completion: @escaping @MainActor @Sendable () -> Void) {
        connection.send(
            content: frame,
            completion: .contentProcessed { [weak self] error in
                MainActor.assumeIsolated {
                    guard let self, self.completion != nil else { return }
                    if let error {
                        self.finish(.failure(error))
                    } else {
                        self.refreshDeadline()
                        completion()
                    }
                }
            }
        )
    }

    private func receiveFrame() {
        receive(TransferFrame.headerSize) { [weak self] header in
            guard let self else { return }
            if case .client(_, let download?) = role {
                guard header == TransferFileFrame.marker else {
                    let length = try TransferFrame.payloadLength(header)
                    receive(length) { [weak self] data in
                        self?.finish(.failure(TransferConnection.Failure.downloadRejected(data)))
                    }
                    return
                }
                receive(TransferFileFrame.lengthSize) { [weak self] length in
                    guard let self else { return }
                    try TransferFileFrame.validate(length, matches: download.byteCount)
                    let output = try TransferOutput(destination: download.destination)
                    stream = .output(output)
                    receiveFile(output.file, remaining: download.byteCount)
                }
                return
            }
            let length = try TransferFrame.payloadLength(header)
            receive(length) { [weak self] payload in
                guard let self else { return }
                switch role {
                case .client: finish(.success(payload))
                case .server(let respond): resolve(payload, respond: respond)
                }
            }
        }
    }

    private func resolve(_ request: Data, respond: @escaping @MainActor (Data) async -> TransferReply) {
        resolution = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let reply = await respond(request)
            guard let self, completion != nil, !Task.isCancelled else {
                if case .file(let file, _) = reply { try? file.close() }
                return
            }
            resolution = nil
            do {
                switch reply {
                case .message(let data):
                    send(try TransferFrame.encode(data)) { [weak self] in self?.finish(.success(Data())) }
                case .file(let file, let byteCount):
                    stream = .source(file)
                    var information = stat()
                    guard fstat(file.fileDescriptor, &information) == 0,
                        information.st_mode & S_IFMT == S_IFREG, information.st_size > 0, UInt64(information.st_size) == byteCount
                    else { throw TransferConnection.Failure.invalidFileLength }
                    try file.seek(toOffset: 0)
                    send(try TransferFileFrame.encode(byteCount)) { [weak self] in
                        self?.sendFile(file, remaining: byteCount)
                    }
                }
            } catch {
                finish(.failure(error))
            }
        }
    }

    private func sendFile(_ file: FileHandle, remaining: UInt64) {
        guard remaining > 0 else {
            finish(.success(Data()))
            return
        }
        do {
            guard let chunk = try file.read(upToCount: Int(min(remaining, Self.chunkSize))), !chunk.isEmpty else {
                throw TransferConnection.Failure.invalidFileLength
            }
            send(chunk) { [weak self] in self?.sendFile(file, remaining: remaining - UInt64(chunk.count)) }
        } catch {
            finish(.failure(error))
        }
    }

    private func receiveFile(_ file: FileHandle, remaining: UInt64) {
        guard remaining > 0 else {
            finish(.success(Data()))
            return
        }
        let count = Int(min(remaining, Self.chunkSize))
        receive(count) { [weak self] chunk in
            try file.write(contentsOf: chunk)
            self?.receiveFile(file, remaining: remaining - UInt64(count))
        }
    }

    private func receive(_ count: Int, completion: @escaping @MainActor @Sendable (Data) throws -> Void) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self, self.completion != nil else { return }
                do {
                    if let error { throw error }
                    guard let data, data.count == count else { throw TransferConnection.Failure.invalidFrame }
                    self.refreshDeadline()
                    try completion(data)
                } catch {
                    self.finish(.failure(error))
                }
            }
        }
    }

    private func finish(_ result: Result<Data, Error>) {
        guard let completion else { return }
        self.completion = nil
        deadline?.cancel()
        deadline = nil
        resolution?.cancel()
        resolution = nil
        connection.stateUpdateHandler = nil
        connection.cancel()
        let stream = self.stream
        self.stream = nil
        do {
            switch stream {
            case .source(let file): try file.close()
            case .output(let output):
                if case .success = result {
                    try output.close(keep: true)
                } else {
                    try output.close(keep: false)
                }
            case nil: break
            }
            completion(result)
        } catch {
            completion(.failure(error))
        }
    }
}
