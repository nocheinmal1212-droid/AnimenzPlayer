import Combine
import CryptoKit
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
    private var respond: (@MainActor (Data) -> Data)?

    isolated deinit { stopListening() }

    func start(identity: SecIdentity, serviceName: String, respond: @escaping @MainActor (Data) -> Data) throws {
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
        case timedOut
    }

    static func request(_ data: Data, endpoint: NWEndpoint, fingerprint: Data) async throws -> Data {
        try Task.checkCancellation()
        guard fingerprint.count == SHA256.Digest.byteCount else { throw Failure.invalidFingerprint }
        let frame = try TransferFrame.encode(data)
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
        let connection = NWConnection(to: endpoint, using: NWParameters(tls: tls, tcp: NWProtocolTCP.Options()))
        let exchange = TransferExchange(connection: connection, role: .client(frame))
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

enum TransferFrame {
    private static let maximumPayload = 4096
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

/// A framed request and reply share a single deadline, including setup and the TLS handshake.
@MainActor
private final class TransferExchange {
    enum Role {
        case client(Data)
        case server(@MainActor (Data) -> Data)
    }

    private let connection: NWConnection
    private let role: Role
    private var completion: ((Result<Data, Error>) -> Void)?
    private var deadline: Task<Void, Never>?
    private var ready = false

    init(connection: NWConnection, role: Role) {
        self.connection = connection
        self.role = role
    }

    func start(completion: @escaping (Result<Data, Error>) -> Void) {
        self.completion = completion
        deadline = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(10))
                self?.finish(.failure(TransferConnection.Failure.timedOut))
            } catch {}
        }
        connection.stateUpdateHandler = { [weak self] state in
            MainActor.assumeIsolated { self?.handle(state) }
        }
        connection.start(queue: .main)
    }

    func cancel() { finish(.failure(CancellationError())) }

    private func handle(_ state: NWConnection.State) {
        guard completion != nil else { return }
        switch state {
        case .ready:
            guard !ready else { return }
            ready = true
            switch role {
            case .client(let frame): send(frame) { [weak self] in self?.receiveFrame() }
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
                        completion()
                    }
                }
            }
        )
    }

    private func receiveFrame() {
        receive(TransferFrame.headerSize) { [weak self] header in
            let length = try TransferFrame.payloadLength(header)
            self?.receive(length) { [weak self] payload in
                guard let self else { return }
                switch role {
                case .client: finish(.success(payload))
                case .server(let respond):
                    let reply = respond(payload)
                    guard completion != nil else { return }
                    let frame = try TransferFrame.encode(reply)
                    send(frame) { [weak self] in self?.finish(.success(reply)) }
                }
            }
        }
    }

    private func receive(_ count: Int, completion: @escaping @MainActor @Sendable (Data) throws -> Void) {
        connection.receive(minimumIncompleteLength: count, maximumLength: count) { [weak self] data, _, _, error in
            MainActor.assumeIsolated {
                guard let self, self.completion != nil else { return }
                do {
                    if let error { throw error }
                    guard let data, data.count == count else { throw TransferConnection.Failure.invalidFrame }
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
        connection.stateUpdateHandler = nil
        connection.cancel()
        completion(result)
    }
}
