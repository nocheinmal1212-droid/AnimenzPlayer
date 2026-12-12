#if os(macOS)
import CryptoKit
import Foundation
import Security
import XCTest
@testable import AnimenzPlayer

@MainActor
final class TransferIdentityTests: XCTestCase {
    func testReopenedIdentityUsesSameLeafCertificateAndSigningKey() async throws {
        let verifyDate = Date(timeIntervalSince1970: 1_785_600_000)
        let record = try TransferIdentity.createRecord(now: verifyDate)
        let original = try TransferIdentity(record: record)
        let reopened = try TransferIdentity(record: record)
        let other = try TransferIdentity(record: TransferIdentity.createRecord(now: verifyDate))

        var leaf: SecCertificate?
        XCTAssertEqual(SecIdentityCopyCertificate(reopened.identity, &leaf), errSecSuccess)
        let certificate = try XCTUnwrap(leaf)
        let leafBytes = SecCertificateCopyData(certificate) as Data
        XCTAssertEqual(reopened.fingerprint, Data(SHA256.hash(data: leafBytes)))
        XCTAssertEqual(reopened.fingerprint, original.fingerprint)
        XCTAssertNotEqual(reopened.fingerprint, other.fingerprint)

        var storedKey: SecKey?
        XCTAssertEqual(SecIdentityCopyPrivateKey(original.identity, &storedKey), errSecSuccess)
        let privateKey = try XCTUnwrap(storedKey)
        let publicKey = try XCTUnwrap(SecCertificateCopyKey(certificate))
        let challenge = Data("local transfer fixture".utf8) as CFData
        let signature = try XCTUnwrap(SecKeyCreateSignature(privateKey, .ecdsaSignatureMessageX962SHA256, challenge, nil))
        XCTAssertTrue(SecKeyVerifySignature(publicKey, .ecdsaSignatureMessageX962SHA256, challenge, signature, nil))

        var evaluation: SecTrust?
        XCTAssertEqual(SecTrustCreateWithCertificates(certificate, SecPolicyCreateBasicX509(), &evaluation), errSecSuccess)
        let trust = try XCTUnwrap(evaluation)
        XCTAssertEqual(SecTrustSetAnchorCertificates(trust, [certificate] as CFArray), errSecSuccess)
        XCTAssertEqual(SecTrustSetAnchorCertificatesOnly(trust, true), errSecSuccess)
        XCTAssertEqual(SecTrustSetNetworkFetchAllowed(trust, false), errSecSuccess)
        XCTAssertEqual(SecTrustSetVerifyDate(trust, verifyDate as CFDate), errSecSuccess)
        XCTAssertTrue(SecTrustEvaluateWithError(trust, nil))
    }

    func testCorruptCertificateAndMismatchedPrivateKeyAreRejected() async throws {
        let data = try TransferIdentity.createRecord()
        let other = try TransferIdentity.createRecord()
        func decodedRecord(_ data: Data) throws -> [String: Any] {
            try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        }
        func assertRejected(_ record: [String: Any]) throws {
            let data = try PropertyListSerialization.data(fromPropertyList: record, format: .binary, options: 0)
            XCTAssertThrowsError(try TransferIdentity(record: data))
        }

        var record = try decodedRecord(data)
        record["privateKey"] = try XCTUnwrap(decodedRecord(other)["privateKey"])
        try assertRejected(record)

        record = try decodedRecord(data)
        var certificate = try XCTUnwrap(record["certificate"] as? Data)
        certificate[certificate.count - 1] ^= 1
        record["certificate"] = certificate
        try assertRejected(record)
    }
}
#endif
