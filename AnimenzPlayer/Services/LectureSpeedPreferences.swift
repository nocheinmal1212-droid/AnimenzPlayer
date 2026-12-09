import Foundation

struct LectureSpeedPreferences {
    private static let defaultKey = "lectureDefaultSpeed"
    private static let overridesKey = "lectureCourseSpeedOverrides"

    private let defaults: UserDefaults?
    private(set) var defaultSpeed: Double
    private var overrides: [String: Double]

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        defaultSpeed = LecturePlaybackSpeed.validated(defaults?.double(forKey: Self.defaultKey) ?? 0) ?? LecturePlaybackSpeed.normal
        overrides =
            defaults?.dictionary(forKey: Self.overridesKey)?.compactMapValues {
                ($0 as? Double).flatMap(LecturePlaybackSpeed.validated)
            } ?? [:]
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
}
