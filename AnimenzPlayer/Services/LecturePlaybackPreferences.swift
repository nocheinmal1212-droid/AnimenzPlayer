import Foundation

struct LecturePlaybackPreferences {
    private static let defaultKey = "lectureDefaultSpeed"
    private static let overridesKey = "lectureCourseSpeedOverrides"
    private static let skipBackwardKey = "lectureSkipBackwardSeconds"
    private static let skipForwardKey = "lectureSkipForwardSeconds"

    private let defaults: UserDefaults?
    private(set) var defaultSpeed: Double
    private var overrides: [String: Double]
    let skipBackward: Double
    let skipForward: Double

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        defaultSpeed = LecturePlaybackSpeed.validated(defaults?.double(forKey: Self.defaultKey) ?? 0) ?? LecturePlaybackSpeed.normal
        overrides =
            defaults?.dictionary(forKey: Self.overridesKey)?.compactMapValues {
                ($0 as? Double).flatMap(LecturePlaybackSpeed.validated)
            } ?? [:]
        skipBackward = Self.skipInterval(defaults?.double(forKey: Self.skipBackwardKey))
        skipForward = Self.skipInterval(defaults?.double(forKey: Self.skipForwardKey))
    }

    func override(for courseID: UUID) -> Double? {
        overrides[courseID.uuidString]
    }

    mutating func setDefault(_ speed: Double) {
        defaultSpeed = speed
        defaults?.set(speed, forKey: Self.defaultKey)
    }

    mutating func setOverride(_ speed: Double?, for courseID: UUID) {
        overrides[courseID.uuidString] = speed
        defaults?.set(overrides, forKey: Self.overridesKey)
    }

    private static func skipInterval(_ seconds: Double?) -> Double {
        guard let seconds, seconds.isFinite, seconds > 0 else { return 15 }
        return seconds
    }
}
