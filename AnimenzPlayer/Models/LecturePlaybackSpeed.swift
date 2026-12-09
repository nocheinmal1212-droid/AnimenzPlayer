import Foundation

nonisolated enum LecturePlaybackSpeed {
    static let normal = 1.0
    static let options = (5...30).map { Double($0) / 10 }

    static func validated(_ rate: Double) -> Double? {
        guard rate.isFinite else { return nil }
        // MediaPlayer supplies a Float, so accept its round-trip precision.
        return options.first { abs($0 - rate) < 0.00001 }
    }

    static func label(for rate: Double) -> String {
        rate.formatted(.number.precision(.fractionLength(0...1))) + "×"
    }
}
