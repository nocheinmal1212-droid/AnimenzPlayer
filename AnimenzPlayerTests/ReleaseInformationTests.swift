import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class ReleaseInformationTests: XCTestCase {
    func testBuildIdentityUsesVersionBuildNumberAndShortCommit() async {
        let release = ReleaseInformation(
            versionNumber: "1.0", buildNumber: "34", releaseCommit: "e83c10d089cdf18", expirationDate: nil
        )

        XCTAssertEqual(release.version, "1.0 (34)")
        XCTAssertEqual(release.commit, "e83c10d")
        XCTAssertEqual(release.commitDisplayValue, "e83c10d")
    }

    func testBuildWithoutCommitOrProfileShowsDevelopmentBuildAndNoExpiry() async throws {
        let bundleURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).bundle", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: bundleURL) }
        #if os(macOS)
        let infoDirectory = bundleURL.appendingPathComponent("Contents", isDirectory: true)
        #else
        let infoDirectory = bundleURL
        #endif
        try FileManager.default.createDirectory(at: infoDirectory, withIntermediateDirectories: true)
        let info = ["CFBundleIdentifier": "example.release-fixture", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1"]
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: infoDirectory.appendingPathComponent("Info.plist"))

        let release = ReleaseInformation(bundle: try XCTUnwrap(Bundle(url: bundleURL)))

        XCTAssertEqual(release.version, "1.0 (1)")
        XCTAssertNil(release.commit)
        XCTAssertEqual(release.commitDisplayValue, "Development build")
        XCTAssertNil(release.expirationDate)
    }

    func testUnpopulatedCommitSettingsShowDevelopmentBuild() async {
        for commit in ["", "$(ANIMENZ_RELEASE_COMMIT)"] {
            let release = ReleaseInformation(versionNumber: "1.0", buildNumber: "1", releaseCommit: commit, expirationDate: nil)

            XCTAssertNil(release.commit)
            XCTAssertEqual(release.commitDisplayValue, "Development build")
        }
    }

    func testReadsExactExpirationFromSignedDataContent() async throws {
        let expiration = Date(timeIntervalSince1970: 1_797_213_532)
        let profile = try profileFixture(["ExpirationDate": expiration, "Name": "Sample iPhone profile"])

        XCTAssertEqual(ReleaseInformation.expirationDate(in: profile), expiration)
    }

    func testReturnsNoExpirationForMissingOrInvalidProfileDate() async throws {
        let missingDate = try profileFixture([:])
        let invalidDate = try profileFixture(["ExpirationDate": "2099-12-31"])

        XCTAssertNil(ReleaseInformation.expirationDate(in: missingDate))
        XCTAssertNil(ReleaseInformation.expirationDate(in: invalidDate))
        XCTAssertNil(ReleaseInformation.expirationDate(in: missingDate.dropLast()))
        XCTAssertNil(ReleaseInformation.expirationDate(in: Data([0x30, 0x80])))
    }

    private func profileFixture(_ values: [String: Any]) throws -> Data {
        let plist = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        let cmsOIDPrefix: [UInt8] = [0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x07]
        let version = Data([0x02, 0x01, 0x01])
        let emptySet = Data([0x31, 0x00])
        let dataOID = element(0x06, Data(cmsOIDPrefix + [0x01]))
        let encapsulated = element(0x30, dataOID + element(0xa0, element(0x04, plist)))
        let signedData = element(0x30, version + emptySet + encapsulated + emptySet)
        let signedDataOID = element(0x06, Data(cmsOIDPrefix + [0x02]))
        return element(0x30, signedDataOID + element(0xa0, signedData))
    }

    private func element(_ tag: UInt8, _ payload: Data) -> Data {
        let length = payload.count
        if length < 128 {
            return Data([tag, UInt8(length)]) + payload
        }
        if length < 256 {
            return Data([tag, 0x81, UInt8(length)]) + payload
        }
        return Data([tag, 0x82, UInt8(length >> 8), UInt8(length & 0xff)]) + payload
    }
}
