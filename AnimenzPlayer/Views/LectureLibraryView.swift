import SwiftUI

struct LectureLibraryView: View {
    let searchText: String
    @EnvironmentObject private var player: PlayerViewModel

    private struct CourseSection: Identifiable {
        let course: LibraryStore.Course
        let tracks: [Track]

        var id: UUID { course.id }
    }

    private var sections: [CourseSection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return player.lectureCourses.compactMap { course in
            if query.isEmpty || course.title.localizedStandardContains(query) {
                return CourseSection(course: course, tracks: course.tracks)
            }
            let matches = course.tracks.filter { $0.title.localizedStandardContains(query) }
            return matches.isEmpty ? nil : CourseSection(course: course, tracks: matches)
        }
    }

    var body: some View {
        let sections = sections
        if player.lectureCourses.isEmpty {
            ContentUnavailableView("No lectures yet", systemImage: "book.closed")
        } else if sections.isEmpty {
            ContentUnavailableView.search(text: searchText)
        } else {
            List(sections) { section in
                Section(section.course.title) {
                    ForEach(section.tracks) { track in
                        Button {
                            player.playLecture(track, in: section.course)
                            Haptics.play(.selection)
                        } label: {
                            LectureRow(track: track)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .listStyle(.plain)
        }
    }
}

private struct LectureRow: View {
    let track: Track
    @EnvironmentObject private var player: PlayerViewModel

    private var isCurrent: Bool { player.currentTrack == track }

    private var statusLabel: LocalizedStringKey {
        switch player.lectureStatus(for: track) {
        case .unplayed: return "Unplayed"
        case .inProgress: return "In progress"
        case .finished: return "Finished"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title)
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                    .fontWeight(isCurrent ? .semibold : .regular)
                Text(statusLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if isCurrent {
                Image(systemName: player.isPlaying ? "speaker.wave.2.fill" : "pause.fill")
                    .foregroundStyle(Color.accentColor)
                    .font(.caption)
                    .accessibilityLabel(player.isPlaying ? "Now playing" : "Paused")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}
