import SwiftUI

struct LectureSkipOptions: View {
    @ObservedObject var player: PlayerViewModel

    var body: some View {
        intervalPicker("Skip Back", direction: .backward)
        intervalPicker("Skip Forward", direction: .forward)
    }

    private func intervalPicker(_ title: LocalizedStringKey, direction: LectureSkipDirection) -> some View {
        Picker(
            title,
            selection: Binding(
                get: { player.lectureSkipInterval(direction) },
                set: { player.setLectureSkipInterval($0, for: direction) }
            )
        ) {
            ForEach(LecturePlaybackPreferences.skipIntervals, id: \.self) { seconds in
                Text("\(seconds) seconds").tag(seconds)
            }
        }
        .pickerStyle(.menu)
    }
}
