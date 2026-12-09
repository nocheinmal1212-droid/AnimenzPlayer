import Combine
import Foundation
import Network

@MainActor
final class TransferPairing: ObservableObject {
    @Published private(set) var message: String?

    #if os(macOS)
    let listener = TransferListener()
    @Published private(set) var pairingCode: String?
    @Published private(set) var hasPairedPhone = false

    private static let phoneAccount = "transfer.phone-credential"
    private var authority = TransferPairingProtocol.Authority()
    private var expirationTask: Task<Void, Never>?
    private var didRestoreSharing = false

    func restoreSharing() {
        guard !didRestoreSharing else { return }
        didRestoreSharing = true
        resumeSharing()
    }

    func resumeSharing() {
        guard listener.state != .ready, listener.state != .starting else { return }
        do {
            try loadPhone()
            guard hasPairedPhone else { return }
            try startListener(with: TransferIdentity.loadOrCreate())
        } catch {
            message = "The Mac couldn’t start sharing. Try again after unlocking your Keychain."
        }
    }

    func offerPairing() {
        do {
            try loadPhone()
            let identity = try TransferIdentity.loadOrCreate()
            let invitation = try TransferPairingProtocol.Invitation(
                fingerprint: identity.fingerprint, secret: TransferPairingProtocol.newSecret()
            )
            try startListener(with: identity)
            authority.advertise(invitation, now: .now)
            pairingCode = invitation.code
            message = nil
            expirationTask?.cancel()
            expirationTask = Task { [weak self] in
                try? await Task.sleep(for: TransferPairingProtocol.invitationLifetime)
                guard !Task.isCancelled else { return }
                self?.clearOffer()
            }
        } catch {
            message = "The Mac couldn’t create a pairing code. Try again after unlocking your Keychain."
        }
    }

    func stopSharing() {
        listener.stop()
        clearOffer()
        message = nil
    }

    func revokePhone() {
        do {
            try TransferKeychain.delete(Self.phoneAccount)
            authority.revoke()
            hasPairedPhone = false
            stopSharing()
        } catch {
            message = "The Mac couldn’t remove the pairing from Keychain."
        }
    }

    private func loadPhone() throws {
        let credential = try TransferKeychain.load(Self.phoneAccount)
        if let credential, credential.count != TransferPairingProtocol.secretLength {
            throw PairingError.invalidCredential
        }
        authority = TransferPairingProtocol.Authority(credential: credential)
        hasPairedPhone = credential != nil
    }

    private func startListener(with identity: TransferIdentity) throws {
        guard listener.state != .ready, listener.state != .starting else { return }
        let suffix = identity.fingerprint.prefix(4).map { String(format: "%02X", $0) }.joined()
        try listener.start(identity: identity.identity, serviceName: "Animenz Library \(suffix)") { [weak self] bytes in
            self?.respond(to: bytes) ?? Data()
        }
        message = nil
    }

    private func clearOffer() {
        expirationTask?.cancel()
        expirationTask = nil
        authority.closeOffer()
        pairingCode = nil
    }

    private func respond(to data: Data) -> Data {
        typealias Wire = TransferPairingProtocol
        var response = Wire.Response(status: .rejected)
        do {
            if let request = try? JSONDecoder().decode(Wire.Request.self, from: data) {
                response = try authority.respond(to: request, now: .now) { credential in
                    try TransferKeychain.save(credential, account: Self.phoneAccount)
                }
            }
            if response.status == .paired {
                hasPairedPhone = true
                pairingCode = nil
            }
        } catch {
            message = "The Mac couldn’t save the pairing in Keychain."
            response = Wire.Response(status: .unavailable)
        }
        return (try? JSONEncoder().encode(response)) ?? Data()
    }
    #elseif os(iOS)
    let discovery = TransferDiscovery()
    @Published private(set) var isPaired = false
    @Published private(set) var isWorking = false

    private struct PairedMac: Codable {
        let fingerprint: Data
        let credential: Data
    }

    private static let macAccount = "transfer.mac-pairing"
    private var pairedMac: PairedMac?
    private var pendingAttempt: (invitation: TransferPairingProtocol.Invitation, secret: Data)?
    private var requestTask: Task<Void, Never>?

    func beginDiscovery() {
        do {
            let data = try TransferKeychain.load(Self.macAccount)
            let saved = try data.map { try JSONDecoder().decode(PairedMac.self, from: $0) }
            if let saved, saved.fingerprint.count != 32 || saved.credential.count != TransferPairingProtocol.secretLength {
                throw PairingError.invalidCredential
            }
            pairedMac = saved
            isPaired = saved != nil
        } catch {
            message = "The iPhone couldn’t read the pairing from Keychain."
        }
        discovery.start()
    }

    func endDiscovery() {
        cancelRequest()
        discovery.stop()
    }

    func pair(code: String, with peer: TransferPeer) {
        guard !isWorking, !isPaired else { return }
        guard let invitation = TransferPairingProtocol.Invitation(code: code) else {
            message = "Paste the full pairing code shown on the Mac."
            return
        }
        do {
            let attempt: Data
            if let pendingAttempt, pendingAttempt.invitation == invitation {
                attempt = pendingAttempt.secret
            } else {
                attempt = try TransferPairingProtocol.newSecret()
                pendingAttempt = (invitation, attempt)
            }
            let request = TransferPairingProtocol.Request(action: .pair, secret: invitation.secret, attempt: attempt)
            exchange(request, peer: peer, fingerprint: invitation.fingerprint) { response in
                guard response.status == .paired, let credential = response.credential,
                    credential.count == TransferPairingProtocol.secretLength
                else {
                    self.message =
                        response.status == .unavailable
                        ? "The Mac couldn’t save the pairing. Try again."
                        : "The Mac declined this code. Create a new code on the Mac and try again."
                    return
                }
                let record = PairedMac(fingerprint: invitation.fingerprint, credential: credential)
                try TransferKeychain.save(try JSONEncoder().encode(record), account: Self.macAccount)
                self.pairedMac = record
                self.isPaired = true
                self.pendingAttempt = nil
                self.message = "Paired with the Mac."
            }
        } catch {
            message = "The iPhone couldn’t start pairing. Try again."
        }
    }

    func checkConnection(with peer: TransferPeer) {
        guard !isWorking, let pairedMac else { return }
        let request = TransferPairingProtocol.Request(action: .authenticate, secret: pairedMac.credential)
        exchange(request, peer: peer, fingerprint: pairedMac.fingerprint) { response in
            self.message =
                response.status == .authenticated
                ? "The paired Mac is available."
                : "The Mac didn’t recognize this pairing. Forget it and pair again."
        }
    }

    func forgetMac() {
        cancelRequest()
        do {
            try TransferKeychain.delete(Self.macAccount)
            pairedMac = nil
            pendingAttempt = nil
            isPaired = false
            message = nil
        } catch {
            message = "The iPhone couldn’t remove the pairing from Keychain."
        }
    }

    private func exchange(
        _ request: TransferPairingProtocol.Request,
        peer: TransferPeer,
        fingerprint: Data,
        receive: @escaping (TransferPairingProtocol.Response) throws -> Void
    ) {
        message = nil
        isWorking = true
        requestTask = Task { [weak self] in
            defer {
                if !Task.isCancelled {
                    self?.isWorking = false
                    self?.requestTask = nil
                }
            }
            let response: TransferPairingProtocol.Response
            do {
                let data = try await TransferConnection.request(
                    JSONEncoder().encode(request), endpoint: peer.endpoint, fingerprint: fingerprint)
                response = try JSONDecoder().decode(TransferPairingProtocol.Response.self, from: data)
                guard response.version == TransferPairingProtocol.version else { throw PairingError.unsupportedResponse }
            } catch {
                if !Task.isCancelled {
                    self?.message = "The iPhone couldn’t reach the Mac or verify its identity."
                }
                return
            }
            guard !Task.isCancelled else { return }
            do {
                try receive(response)
            } catch {
                self?.message = "The iPhone couldn’t save the pairing in Keychain. Try again with the same code."
            }
        }
    }

    private func cancelRequest() {
        requestTask?.cancel()
        requestTask = nil
        isWorking = false
    }
    #endif

    private enum PairingError: Error {
        case invalidCredential
        case unsupportedResponse
    }
}
