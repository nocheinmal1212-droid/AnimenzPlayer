import Foundation

struct LecturePlaybackPreferences {
    static let skipIntervals = [5, 10, 15, 30, 45, 60]
    private static let defaultKey = "lectureDefaultSpeed"
    private static let overridesKey = "lectureCourseSpeedOverrides"
    private static let skipBackwardKey = "lectureSkipBackwardSeconds"
    private static let skipForwardKey = "lectureSkipForwardSeconds"

    private let defaults: UserDefaults?
    private(set) var defaultSpeed: Double
    private var overrides: [String: Double]
    private(set) var skipBackward: Int
    private(set) var skipForward: Int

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

    func skipInterval(_ direction: LectureSkipDirection) -> Int {
        direction == .backward ? skipBackward : skipForward
    }

    mutating func setSkipInterval(_ seconds: Int, for direction: LectureSkipDirection) {
        switch direction {
        case .backward:
            skipBackward = seconds
            defaults?.set(seconds, forKey: Self.skipBackwardKey)
        case .forward:
            skipForward = seconds
            defaults?.set(seconds, forKey: Self.skipForwardKey)
        }
    }

    private static func skipInterval(_ seconds: Double?) -> Int {
        Self.skipIntervals.first { Double($0) == seconds } ?? 15
    }
}
