import Foundation
import Security

enum TransferPairingProtocol {
    static let version = 1
    static let secretLength = 32
    static let invitationLifetime: Duration = .seconds(600)

    static func serviceName(fingerprint: Data) -> String {
        let suffix = fingerprint.prefix(4).map { String(format: "%02X", $0) }.joined()
        return "Animenz Library \(suffix)"
    }

    struct Invitation: Equatable {
        private static let prefix = "ANIMENZ1-"

        let fingerprint: Data
        let secret: Data

        init(fingerprint: Data, secret: Data) {
            self.fingerprint = fingerprint
            self.secret = secret
        }

        init?(code: String) {
            let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
            guard code.hasPrefix(Self.prefix),
                code.utf8.count == Self.prefix.utf8.count + 88,
                let bytes = Data(base64Encoded: String(code.dropFirst(Self.prefix.count))), bytes.count == 64
            else { return nil }
            fingerprint = Data(bytes.prefix(32))
            secret = Data(bytes.suffix(32))
        }

        var code: String {
            Self.prefix + (fingerprint + secret).base64EncodedString()
        }
    }

    struct Request: Codable {
        enum Action: String, Codable {
            case pair
            case authenticate
        }

        var version = TransferPairingProtocol.version
        let action: Action
        let secret: Data
        var attempt: Data?
    }

    struct Response: Codable, Equatable {
        enum Status: String, Codable {
            case paired
            case authenticated
            case rejected
            case unavailable
        }

        var version = TransferPairingProtocol.version
        let status: Status
        var credential: Data?
    }

    #if os(macOS)
    struct Authority {
        private struct Offer {
            let invitation: Invitation
            let expiration: ContinuousClock.Instant
            var attempt: Data?
        }

        private(set) var credential: Data?
        private var offer: Offer?

        init(credential: Data? = nil) {
            self.credential = credential
        }

        mutating func advertise(_ invitation: Invitation, now: ContinuousClock.Instant) {
            offer = Offer(invitation: invitation, expiration: now.advanced(by: invitationLifetime))
        }

        mutating func closeOffer() {
            offer = nil
        }

        mutating func revoke() {
            credential = nil
            closeOffer()
        }

        func authenticates(_ supplied: Data) -> Bool {
            supplied.count == secretLength && credential.map { secretsMatch($0, supplied) } == true
        }

        mutating func respond(
            to request: Request,
            now: ContinuousClock.Instant,
            saveCredential: (Data) throws -> Void
        ) throws -> Response {
            guard request.version == version, request.secret.count == secretLength else {
                return Response(status: .rejected)
            }

            switch request.action {
            case .authenticate:
                let valid = request.attempt == nil && authenticates(request.secret)
                return Response(status: valid ? .authenticated : .rejected)
            case .pair:
                guard let offer, now < offer.expiration, let attempt = request.attempt, attempt.count == secretLength,
                    secretsMatch(offer.invitation.secret, request.secret)
                else { return Response(status: .rejected) }

                // An interrupted reply can be retried by the original phone. A second
                // attempt with the same invitation cannot claim or replace its credential.
                if let previousAttempt = offer.attempt {
                    guard secretsMatch(previousAttempt, attempt), let credential else { return Response(status: .rejected) }
                    return Response(status: .paired, credential: credential)
                }

                let issued = try newSecret()
                try saveCredential(issued)
                credential = issued
                self.offer?.attempt = attempt
                return Response(status: .paired, credential: issued)
            }
        }
    }
    #endif

    static func newSecret() throws -> Data {
        var secret = Data(count: secretLength)
        let status = secret.withUnsafeMutableBytes { buffer -> OSStatus in
            guard let address = buffer.baseAddress else { return errSecParam }
            return SecRandomCopyBytes(kSecRandomDefault, buffer.count, address)
        }
        guard status == errSecSuccess else { throw RandomnessError.unavailable }
        return secret
    }

    private static func secretsMatch(_ expected: Data, _ supplied: Data) -> Bool {
        guard expected.count == supplied.count else { return false }
        return zip(expected, supplied).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private enum RandomnessError: Error {
        case unavailable
    }
}
