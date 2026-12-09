#if targetEnvironment(simulator)
import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class ReleaseSettingsTests: XCTestCase {
    func testRefreshUsesTheCurrentBuildAndClearsAnEarlierProfileExpiry() async throws {
        let suite = "ReleaseSettingsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let expiry = Date(timeIntervalSince1970: 1_800_000_000)
        ReleaseSettings.refresh(
            ReleaseInformation(versionNumber: "1.0", buildNumber: "34", releaseCommit: "e83c10d40", expirationDate: expiry),
            defaults: defaults
        )
        XCTAssertEqual(defaults.string(forKey: "ReleaseVersion"), "1.0 (34)")
        XCTAssertEqual(defaults.string(forKey: "ReleaseCommit"), "e83c10d")
        XCTAssertEqual(
            defaults.string(forKey: "ReleaseInstallExpires"),
            DateFormatter.localizedString(from: expiry, dateStyle: .medium, timeStyle: .short)
        )

        ReleaseSettings.refresh(
            ReleaseInformation(versionNumber: "1.0", buildNumber: "35", releaseCommit: nil, expirationDate: nil),
            defaults: defaults
        )
        XCTAssertEqual(defaults.string(forKey: "ReleaseVersion"), "1.0 (35)")
        XCTAssertEqual(defaults.string(forKey: "ReleaseCommit"), "Development build")
        XCTAssertNil(defaults.string(forKey: "ReleaseInstallExpires"))
    }

    func testSimulatorSettingsOmitsTheExpiryRow() async throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Root", withExtension: "plist", subdirectory: "Settings.bundle"))
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        let specifiers = try XCTUnwrap(plist["PreferenceSpecifiers"] as? [[String: Any]])

        XCTAssertEqual(specifiers.compactMap { $0["Title"] as? String }, ["About", "Version", "Commit"])
        XCTAssertEqual(
            specifiers.compactMap { $0["Type"] as? String },
            ["PSGroupSpecifier", "PSTitleValueSpecifier", "PSTitleValueSpecifier"]
        )
        XCTAssertEqual(specifiers.compactMap { $0["Key"] as? String }, ["ReleaseVersion", "ReleaseCommit"])
    }
}
#endif
