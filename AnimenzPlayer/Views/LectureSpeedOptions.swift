import SwiftUI

struct LectureSpeedOptions: View {
    @ObservedObject var player: PlayerViewModel

    var body: some View {
        Picker(
            "This Course",
            selection: Binding(
                get: { player.currentLectureSpeedOverride },
                set: player.setCurrentLectureSpeedOverride
            )
        ) {
            Text("Use Default (\(LecturePlaybackSpeed.label(for: player.lectureDefaultSpeed)))")
                .tag(nil as Double?)
            ForEach(LecturePlaybackSpeed.options, id: \.self) { speed in
                Text(verbatim: LecturePlaybackSpeed.label(for: speed))
                    .tag(Optional(speed))
            }
        }
        .pickerStyle(.menu)

        Picker(
            "Default Speed",
            selection: Binding(
                get: { player.lectureDefaultSpeed },
                set: player.setLectureDefaultSpeed
            )
        ) {
            ForEach(LecturePlaybackSpeed.options, id: \.self) { speed in
                Text(verbatim: LecturePlaybackSpeed.label(for: speed))
                    .tag(speed)
            }
        }
        .pickerStyle(.menu)
    }
}
