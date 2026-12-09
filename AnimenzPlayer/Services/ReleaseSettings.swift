#if os(iOS)
import Foundation

enum ReleaseSettings {
    static func refresh(_ release: ReleaseInformation = .current, defaults: UserDefaults = .standard) {
        // The Settings app reads these values through the Settings.bundle preference keys.
        defaults.set(release.version, forKey: "ReleaseVersion")
        defaults.set(release.commitDisplayValue, forKey: "ReleaseCommit")
        let installExpiry = release.expirationDate.map {
            DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short)
        }
        defaults.set(installExpiry, forKey: "ReleaseInstallExpires")
    }
}
#endif
