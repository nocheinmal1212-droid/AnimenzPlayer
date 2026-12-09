#if os(macOS)
import CryptoKit
import Foundation
import Security

struct TransferIdentity {
    enum Failure: Error {
        case invalidRecord
        case randomBytes(OSStatus)
    }

    let identity: SecIdentity
    let fingerprint: Data

    private static let account = "mac-tls-identity"

    private struct Record: Codable {
        let version: Int
        let privateKey: Data
        let certificate: Data
        let fingerprint: Data
    }

    static func loadOrCreate() throws -> TransferIdentity {
        if let record = try TransferKeychain.load(account) {
            return try TransferIdentity(record: record)
        }
        let record = try createRecord()
        let identity = try TransferIdentity(record: record)
        if try TransferKeychain.insertIfAbsent(record, account: account) { return identity }

        guard let existing = try TransferKeychain.load(account) else { throw Failure.invalidRecord }
        return try TransferIdentity(record: existing)
    }

    init(record data: Data) throws {
        let record = try PropertyListDecoder().decode(Record.self, from: data)
        let fingerprint = Data(SHA256.hash(data: record.certificate))
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 256,
        ]
        guard record.version == 1, record.fingerprint == fingerprint,
            let certificate = SecCertificateCreateWithData(nil, record.certificate as CFData),
            let privateKey = SecKeyCreateWithData(record.privateKey as CFData, attributes as CFDictionary, nil),
            let identity = SecIdentityCreate(nil, certificate, privateKey)
        else { throw Failure.invalidRecord }

        self.identity = identity
        self.fingerprint = fingerprint
    }

    static func createRecord(now: Date = .now) throws -> Data {
        let key = P256.Signing.PrivateKey()
        let certificate = try makeCertificate(key: key, now: now)
        let record = Record(
            version: 1, privateKey: key.x963Representation, certificate: certificate,
            fingerprint: Data(SHA256.hash(data: certificate))
        )
        return try PropertyListEncoder().encode(record)
    }

    private static func makeCertificate(key: P256.Signing.PrivateKey, now: Date) throws -> Data {
        var serial = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, serial.count, &serial)
        guard status == errSecSuccess else { throw Failure.randomBytes(status) }
        serial[0] |= 1

        // The OIDs below identify ECDSA with SHA-256, EC public keys, P-256, and commonName.
        let signatureAlgorithm = DER.sequence(DER.oid([0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02]))
        let publicKeyAlgorithm = DER.sequence(
            DER.oid([0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01]),
            DER.oid([0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07])
        )
        let name = DER.sequence(
            DER.wrap(
                0x31,
                DER.sequence(
                    DER.oid([0x55, 0x04, 0x03]), DER.wrap(0x0c, Data("Animenz Player Transfer".utf8))
                )))
        // Pairing reads the exact certificate hash. Allow small clock differences at setup.
        let validity = DER.sequence(
            DER.time(now.addingTimeInterval(-86_400)),
            DER.time(now.addingTimeInterval(10 * 365 * 86_400))
        )
        let subjectPublicKey = DER.sequence(publicKeyAlgorithm, DER.bitString(key.publicKey.x963Representation))
        // Extended key usage restricts the certificate to TLS server authentication.
        let serverAuth = DER.sequence(DER.oid([0x2b, 0x06, 0x01, 0x05, 0x05, 0x07, 0x03, 0x01]))
        let extendedKeyUsage = DER.sequence(DER.oid([0x55, 0x1d, 0x25]), DER.wrap(0x04, serverAuth))
        let extensions = DER.wrap(0xa3, DER.sequence(extendedKeyUsage))
        let body = DER.sequence(
            DER.wrap(0xa0, DER.integer([2])), DER.integer(serial), signatureAlgorithm,
            name, validity, name, subjectPublicKey, extensions
        )
        let signature = try key.signature(for: body).derRepresentation
        return DER.sequence(body, signatureAlgorithm, DER.bitString(signature))
    }

    private enum DER {
        static func sequence(_ elements: Data...) -> Data {
            wrap(0x30, elements.reduce(into: Data()) { $0.append($1) })
        }

        static func oid(_ bytes: [UInt8]) -> Data { wrap(0x06, Data(bytes)) }

        static func integer(_ bytes: [UInt8]) -> Data {
            let significant = bytes.drop { $0 == 0 }
            guard let first = significant.first else { return wrap(0x02, Data([0])) }
            let contents = first & 0x80 == 0 ? Data(significant) : Data([0]) + Data(significant)
            return wrap(0x02, contents)
        }

        static func bitString(_ data: Data) -> Data { wrap(0x03, Data([0]) + data) }

        static func time(_ date: Date) -> Data {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .gmt
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = calendar
            formatter.timeZone = .gmt
            let year = calendar.component(.year, from: date)
            let isUTCTime = (1950..<2050).contains(year)
            formatter.dateFormat = isUTCTime ? "yyMMddHHmmss'Z'" : "yyyyMMddHHmmss'Z'"
            return wrap(isUTCTime ? 0x17 : 0x18, Data(formatter.string(from: date).utf8))
        }

        static func wrap(_ tag: UInt8, _ contents: Data) -> Data {
            var result = Data([tag])
            var length = contents.count
            if length < 128 {
                result.append(UInt8(length))
            } else {
                var lengthBytes: [UInt8] = []
                while length != 0 {
                    lengthBytes.append(UInt8(truncatingIfNeeded: length))
                    length >>= 8
                }
                result.append(0x80 | UInt8(lengthBytes.count))
                result.append(contentsOf: lengthBytes.reversed())
            }
            result.append(contents)
            return result
        }
    }
}
#endif
