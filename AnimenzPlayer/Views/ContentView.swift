import SwiftUI

/// Top-level view. Hosts the track list, player bar, error banner, filter
/// picker, search-driven ranking, scope indicator, and themed
/// ambient background.
struct ContentView: View {
    @EnvironmentObject var player: PlayerViewModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var collection: LibraryCollection = .music
    @State private var musicSearchText = ""
    @State private var lectureSearchText = ""
    @State private var showsTransferPairing = false
    #if os(iOS)
    @AppStorage("releaseExpiryReminderDismissedAt") private var reminderDismissedAt: Double?
    @State private var expiryDeadline: String?
    #endif

    // MARK: - List filter

    private enum LibraryCollection {
        case music
        case lectures
    }

    enum ListFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case favorites = "Favorites"
        case recent = "Recent"
        var id: String { rawValue }

        var systemImage: String {
            switch self {
            case .all: return "music.note.list"
            case .favorites: return "heart.fill"
            case .recent: return "clock.fill"
            }
        }
    }

    @State private var filter: ListFilter = .all

    // MARK: - Derived

    private var collectionSearch: Binding<String> {
        switch collection {
        case .music: return $musicSearchText
        case .lectures: return $lectureSearchText
        }
    }

    private var collectionSearchPrompt: Text {
        switch collection {
        case .music: return Text("Search Music")
        case .lectures: return Text("Search Lectures")
        }
    }

    /// Base list of tracks per the current filter (before search ranking).
    private var baseTracks: [Track] {
        switch filter {
        case .all: return player.tracks
        case .favorites: return player.favoriteTracks
        case .recent: return player.recentlyPlayedTracks
        }
    }

    /// The tracks to display. Search goes through `SearchEngine.rank`
    /// so typing "AOT" returns Attack on Titan tracks, etc.
    private var filteredTracks: [Track] {
        SearchEngine.rank(musicSearchText, in: baseTracks)
    }

    /// The scope to capture when the user starts playback right now. A
    /// non-empty search wins; otherwise it mirrors the filter picker.
    private var currentPlayScope: PlaybackScope {
        let trimmed = musicSearchText.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            return .search(query: trimmed, results: filteredTracks)
        }
        switch filter {
        case .all: return .all
        case .favorites: return .favorites
        case .recent: return .recent
        }
    }

    // MARK: - Body

    var body: some View {
        // Keep search/toolbar on a stable host inside NavigationStack so
        // empty-state swaps preserve the toolbar. Paint ambient artwork as a
        // background to preserve safe areas, window chrome, and hit-testing.
        // See docs/architecture.md for these layout constraints.
        NavigationStack {
            ZStack {
                #if os(iOS)
                VStack(spacing: 0) {
                    topNotice
                    CollectionPicker(selection: $collection)
                    contentBody
                    bottomAccessories
                }
                #else
                contentBody
                #endif
            }
            #if os(iOS)
            .searchable(
                text: collectionSearch,
                placement: .navigationBarDrawer(displayMode: .always),
                prompt: collectionSearchPrompt
            )
            #else
            .searchable(text: collectionSearch, prompt: collectionSearchPrompt)
            #endif
            .navigationTitle("Animenz")
            #if os(macOS)
            .navigationSubtitle(player.currentTrack?.title ?? "")
            #endif
            .toolbar {
                #if os(macOS)
                ToolbarItem(placement: .principal) {
                    CollectionPicker(selection: $collection)
                }
                #endif
                if collection == .music {
                    ToolbarItem(placement: .primaryAction) {
                        filterPicker
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Device Pairing", systemImage: "link") {
                        showsTransferPairing = true
                    }
                    .labelStyle(.iconOnly)
                    #if os(macOS)
                    .help("Device Pairing")
                    #endif
                }
            }
        }
        .sheet(isPresented: $showsTransferPairing) {
            TransferPairingView()
        }
        .background {
            AmbientBackground(scope: player.isPlayingLecture ? .all : player.currentScope, library: player.tracks)
                .ignoresSafeArea()
        }
        #if os(macOS)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomAccessories
        }
        #endif
        .animation(
            .spring(duration: 0.4, bounce: 0.12),
            value: player.currentScope
        )
        .animation(
            .spring(duration: 0.45, bounce: 0.15),
            value: player.currentTrack != nil
        )
        #if os(macOS)
        .overlay(alignment: .top) {
            if let error = player.currentError {
                errorNotice(error)
            }
        }
        #endif
        .animation(.spring(duration: 0.3), value: player.currentError?.id)
        #if os(iOS)
        .onChange(of: scenePhase, initial: true) { _, newPhase in
            if newPhase == .active {
                refreshExpiryReminder()
            }
        }
        #endif
        .onChange(of: scenePhase) { _, newPhase in
            PlaybackDiagnostics.record("scene.changed", ["phase": String(describing: newPhase)])
            if newPhase == .background || newPhase == .inactive {
                player.flushPendingState()
            }
        }
    }

    // MARK: - Content

    /// The conditional content region. Lives inside a stable host in `body` so
    /// modifiers like `.searchable` and `.toolbar` on the host survive
    /// the list/empty-state swap.
    @ViewBuilder
    private var contentBody: some View {
        switch collection {
        case .music:
            musicBody
        case .lectures:
            LectureLibraryView(searchText: lectureSearchText)
        }
    }

    @ViewBuilder
    private var musicBody: some View {
        if player.tracks.isEmpty {
            emptyState
        } else if filteredTracks.isEmpty {
            filterEmptyState
        } else {
            TrackListView(
                tracks: filteredTracks,
                scope: currentPlayScope
            )
        }
    }

    /// The scope chip and player bar share a footer beneath the library.
    @ViewBuilder
    private var bottomAccessories: some View {
        VStack(spacing: 8) {
            if !player.isPlayingLecture, player.currentScope.isRestricted, player.currentTrack != nil {
                ScopeIndicator(scope: player.currentScope) {
                    player.clearScope()
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if player.currentTrack != nil {
                PlayerBarView(sleepTimer: player.sleepTimer)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Subviews

    #if os(iOS)
    @ViewBuilder
    private var topNotice: some View {
        if let error = player.currentError {
            errorNotice(error)
        } else if let expiryDeadline {
            ReleaseExpiryNotice(deadline: expiryDeadline) {
                reminderDismissedAt = Date().timeIntervalSinceReferenceDate
                self.expiryDeadline = nil
            }
        }
    }

    private func refreshExpiryReminder() {
        let now = Date()
        let dismissedAt = reminderDismissedAt.map(Date.init(timeIntervalSinceReferenceDate:))
        if let expirationDate = ReleaseInformation.current.expirationDate,
            ReleaseExpiryReminder.shouldShow(expirationDate: expirationDate, now: now, dismissedAt: dismissedAt)
        {
            expiryDeadline = ReleaseExpiryReminder.deadline(for: expirationDate, now: now)
        } else {
            expiryDeadline = nil
        }
    }
    #endif

    private func errorNotice(_ error: PlayerError) -> some View {
        ErrorBanner(error: error) { player.currentError = nil }
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .task(id: error.id) {
                try? await Task.sleep(for: .seconds(5))
                if player.currentError?.id == error.id {
                    player.currentError = nil
                }
            }
    }

    private struct CollectionPicker: View {
        let selection: Binding<LibraryCollection>
        #if os(iOS)
        @Environment(\.isSearching) private var isSearching
        #endif

        @ViewBuilder
        var body: some View {
            #if os(iOS)
            if !isSearching {
                picker
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
            }
            #else
            picker.fixedSize()
            #endif
        }

        private var picker: some View {
            Picker("Collection", selection: selection) {
                Text("Music").tag(LibraryCollection.music)
                Text("Lectures").tag(LibraryCollection.lectures)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
    }

    private var filterPicker: some View {
        Picker("Filter", selection: $filter) {
            ForEach(ListFilter.allCases) { option in
                Label(option.rawValue, systemImage: option.systemImage)
                    .tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "music.note.list")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("No music yet")
                .font(.headline)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var filterEmptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: filterEmptyIcon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(filterEmptyTitle)
                .font(.headline)
            Text(filterEmptyMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var filterEmptyIcon: String {
        musicSearchText.isEmpty ? filter.systemImage : "magnifyingglass"
    }

    private var filterEmptyTitle: String {
        if !musicSearchText.isEmpty { return "No results" }
        switch filter {
        case .all: return "No tracks match"
        case .favorites: return "No favorites yet"
        case .recent: return "Nothing played yet"
        }
    }

    private var filterEmptyMessage: String {
        if !musicSearchText.isEmpty {
            return "Try a different search term. Aliases like AOT, JJK, or SAO are supported."
        }
        switch filter {
        case .all: return "Try a different search term."
        case .favorites: return "Tap the heart on any track to add it to favorites."
        case .recent: return "Play a track and it'll show up here."
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(TransferPairing())
        .environmentObject(
            PlayerViewModel(
                library: LibraryStore(autoload: false),
                engine: AVPlayerEngine(),
                persistence: PersistenceStore(fileURL: nil)
            ))
}
