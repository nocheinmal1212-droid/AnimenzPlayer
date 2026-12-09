import Darwin
import Foundation

/// Stores complete item packages in an app-owned directory supplied by the caller.
nonisolated struct RuntimeLibrary: Sendable {
    enum MutationError: Error, Equatable {
        case invalidRoot
        case invalidPackage
        case itemAlreadyExists
    }

    struct Item: Identifiable, Equatable {
        let id: UUID
        let title: String
        let audioURL: URL
        let artworkURL: URL?
        let bundledFilename: String?
    }

    struct Course: Identifiable, Equatable {
        let id: UUID
        let title: String
        let items: [Item]
    }

    struct Snapshot {
        let music: [Item]
        let courses: [Course]
    }

    struct CourseMembership: Codable, Equatable {
        let id: UUID
        let title: String
        let position: Int
    }

    struct Manifest: Codable, Equatable {
        enum Collection: String, Codable {
            case music
            case lectures
        }

        let version: Int
        let collection: Collection
        let title: String
        let audio: String
        let artwork: String?
        let course: CourseMembership?
        let bundledFilename: String?

        var isValid: Bool {
            guard version == 1, !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            switch collection {
            case .music:
                if let bundledFilename {
                    guard RuntimeLibrary.isBasename(bundledFilename),
                        RuntimeLibrary.audioExtensions.contains((bundledFilename as NSString).pathExtension.lowercased())
                    else {
                        return false
                    }
                }
                return course == nil
            case .lectures:
                guard let course, bundledFilename == nil else { return false }
                return course.position > 0 && !course.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }

        var isInstallable: Bool {
            isValid && bundledFilename == nil
                && RuntimeLibrary.isMediaFilename(audio, extensions: RuntimeLibrary.audioExtensions)
                && artwork.map { RuntimeLibrary.isMediaFilename($0, extensions: RuntimeLibrary.artworkExtensions) } != false
        }
    }

    private struct Package {
        let item: Item
        let manifest: Manifest
    }

    private struct CourseEntry {
        let item: Item
        let membership: CourseMembership
    }

    private static let audioExtensions: Set<String> = ["m4a", "mp3", "aac", "wav", "flac", "aiff", "caf"]
    private static let artworkExtensions: Set<String> = ["jpg", "jpeg", "png", "webp"]
    private static let invalidBasenameCharacters = CharacterSet(charactersIn: "/\\\0")
    private static let stagingPrefix = ".item-staging-"
    static let manifestFilename = "item.json"

    let root: URL

    static func packageName(for id: UUID) -> String {
        id.uuidString.lowercased()
    }

    /// Checks whether the package at an expected identifier is complete.
    func item(id: UUID) -> Item? {
        readPackage(at: packageURL(for: id))?.item
    }

    /// Copy prepared media into a validated package and publish it atomically.
    /// The caller retains ownership of the source files. A duplicate ID fails
    /// without replacing the item. Use `item(id:)` to check an existing ID.
    func install(
        id: UUID,
        manifest: Manifest,
        audioURL: URL,
        artworkURL: URL?,
        validateMedia: (Item) throws -> Void = { _ in }
    ) throws {
        guard manifest.isInstallable, audioURL.isFileURL,
            (manifest.artwork == nil) == (artworkURL == nil), artworkURL?.isFileURL != false
        else { throw MutationError.invalidPackage }

        let files = FileManager.default
        let destination = packageURL(for: id)
        try withStaging { stage in
            guard try fileType(at: destination) == nil else { throw MutationError.itemAlreadyExists }
            guard try fileType(at: audioURL) == .typeRegular,
                try artworkURL.map({ try fileType(at: $0) == .typeRegular }) != false
            else { throw MutationError.invalidPackage }
            let package = stage.packageURL(for: id)
            try files.createDirectory(at: package, withIntermediateDirectories: false)
            try files.copyItem(at: audioURL, to: package.appendingPathComponent(manifest.audio, isDirectory: false))
            if let name = manifest.artwork, let artworkURL {
                try files.copyItem(at: artworkURL, to: package.appendingPathComponent(name, isDirectory: false))
            }
            let data = try JSONEncoder().encode(manifest)
            try data.write(to: package.appendingPathComponent(Self.manifestFilename, isDirectory: false))
            guard let item = stage.item(id: id), manifest.artwork == nil || item.artworkURL != nil else {
                throw MutationError.invalidPackage
            }
            try validateMedia(item)
            do {
                try files.moveItem(at: package, to: destination)
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                throw MutationError.itemAlreadyExists
            }
        }
    }

    func exportForTransfer(id: UUID) throws -> TransferSource {
        guard let package = transferPackage(at: packageURL(for: id)) else { throw TransferError.unavailableItem }

        let audio = try FileFingerprint(contentsOf: package.item.audioURL)
        let artwork = try package.item.artworkURL.map(FileFingerprint.init(contentsOf:))
        guard audio.isValid, artwork?.isValid != false else { throw TransferError.damagedMedia }

        return TransferSource(
            descriptor: TransferDescriptor(
                version: TransferDescriptor.currentVersion, id: id, manifest: package.manifest, audio: audio, artwork: artwork),
            audioURL: package.item.audioURL,
            artworkURL: package.item.artworkURL
        )
    }

    func containsCompleteTransferItem(id: UUID) -> Bool {
        completeTransferItem(at: packageURL(for: id)) != nil
    }

    #if os(macOS)
    func transferItemIDs(after cursor: UUID?, limit: Int) throws -> [UUID] {
        let after = cursor.map(Self.packageName(for:)) ?? ""
        let candidates = try visiblePackageURLs().sorted { $0.lastPathComponent < $1.lastPathComponent }
        return Array(
            candidates.lazy.filter { $0.lastPathComponent > after }
                .compactMap { self.completeTransferItem(at: $0)?.id }.prefix(limit))
    }

    func openTransferMedia(id: UUID, artwork: Bool) throws -> (file: FileHandle, byteCount: UInt64) {
        guard let package = transferPackage(at: packageURL(for: id)),
            let url = artwork ? package.item.artworkURL : package.item.audioURL
        else { throw TransferError.unavailableItem }

        // Open relative to the validated directories and inspect the opened file itself.
        // This keeps concurrent replacement from redirecting the read through a symlink.
        let directoryFlags = O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC
        let rootDescriptor = open(root.path, directoryFlags)
        guard rootDescriptor >= 0 else { throw TransferError.unavailableItem }
        defer { close(rootDescriptor) }
        let packageDescriptor = openat(rootDescriptor, Self.packageName(for: id), directoryFlags)
        guard packageDescriptor >= 0 else { throw TransferError.unavailableItem }
        defer { close(packageDescriptor) }
        let descriptor = openat(packageDescriptor, url.lastPathComponent, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw TransferError.unavailableItem }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else {
            close(descriptor)
            throw TransferError.unavailableItem
        }
        return (FileHandle(fileDescriptor: descriptor, closeOnDealloc: true), UInt64(info.st_size))
    }
    #endif

    func receiveTransfer(_ descriptor: TransferDescriptor, audioURL: URL, artworkURL: URL? = nil) throws -> TransferReceipt {
        guard descriptor.isValid else { throw TransferError.invalidDescriptor }

        do {
            try install(id: descriptor.id, manifest: descriptor.manifest, audioURL: audioURL, artworkURL: artworkURL) { item in
                guard try Self.mediaMatches(item, descriptor: descriptor) else { throw TransferError.damagedMedia }
                try Task.checkCancellation()
            }
            return .installed
        } catch MutationError.itemAlreadyExists {
            guard let package = readPackage(at: packageURL(for: descriptor.id)), package.manifest == descriptor.manifest,
                try Self.mediaMatches(package.item, descriptor: descriptor)
            else { throw MutationError.itemAlreadyExists }
            return .alreadyPresent
        }
    }

    func remove(id: UUID) throws {
        guard item(id: id) != nil else { return }
        try withStaging { stage in
            // Hide the item atomically before deleting the package contents.
            try FileManager.default.moveItem(at: packageURL(for: id), to: stage.packageURL(for: id))
        }
    }

    /// A process interrupted before cleanup can leave a hidden package behind.
    /// Clean only directories named by our writer whose owning process has exited.
    func discardAbandonedStaging() throws {
        guard try rootExists() else { return }
        let files = FileManager.default
        let directories = try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        for directory in directories {
            let name = directory.lastPathComponent
            guard name.hasPrefix(Self.stagingPrefix) else { continue }
            let components = name.dropFirst(Self.stagingPrefix.count).split(separator: "-", maxSplits: 1)
            guard components.count == 2, let owner = pid_t(components[0]), owner > 0, String(owner) == components[0] else { continue }
            let identifier = String(components[1])
            guard UUID(uuidString: identifier)?.uuidString == identifier,
                kill(owner, 0) == -1, errno == ESRCH,
                try fileType(at: directory) == .typeDirectory
            else { continue }
            try files.removeItem(at: directory)
        }
    }

    /// A missing root represents an empty library. Malformed or incomplete item packages
    /// are skipped individually so usable items remain available.
    func scan(including bundledLectures: RuntimeLibrary? = nil) throws -> Snapshot {
        let runtimePackages = try visiblePackageURLs().compactMap(readPackage(at:))
        var packages = runtimePackages
        if let bundledLectures {
            let runtimeIDs = Set(runtimePackages.map(\.item.id))
            do {
                packages += try bundledLectures.visiblePackageURLs()
                    .compactMap(bundledLectures.readPackage(at:))
                    .filter { $0.manifest.collection == .lectures && !runtimeIDs.contains($0.item.id) }
            } catch {
                PlaybackDiagnostics.record("library.bundled_lectures_scan_failed", PlaybackDiagnostics.errorFields(error))
            }
        }

        var music: [Item] = []
        var entriesByCourse: [UUID: [CourseEntry]] = [:]
        for package in packages {
            if let membership = package.manifest.course {
                entriesByCourse[membership.id, default: []].append(CourseEntry(item: package.item, membership: membership))
            } else {
                music.append(package.item)
            }
        }

        let courses = entriesByCourse.compactMap { (id, entries) -> Course? in
            let ordered = entries.sorted {
                ($0.membership.position, $0.item.id.uuidString) < ($1.membership.position, $1.item.id.uuidString)
            }
            guard let first = ordered.first else { return nil }
            return Course(id: id, title: first.membership.title, items: ordered.map(\.item))
        }

        return Snapshot(
            music: music.sorted { ($0.title, $0.id.uuidString) < ($1.title, $1.id.uuidString) },
            courses: courses.sorted { ($0.title, $0.id.uuidString) < ($1.title, $1.id.uuidString) }
        )
    }

    private func packageURL(for id: UUID) -> URL {
        root.appendingPathComponent(Self.packageName(for: id), isDirectory: true)
    }

    /// The caller removes this directory after finishing. Startup also removes abandoned writer stages.
    func createStagingDirectory() throws -> URL {
        let files = FileManager.default
        if try !rootExists() {
            try files.createDirectory(at: root, withIntermediateDirectories: true)
        }
        let owner = ProcessInfo.processInfo.processIdentifier
        let directory = root.appendingPathComponent("\(Self.stagingPrefix)\(owner)-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    private func withStaging(_ operation: (RuntimeLibrary) throws -> Void) throws {
        let directory = try createStagingDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try operation(RuntimeLibrary(root: directory))
    }

    private func visiblePackageURLs() throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            )
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return []
        }
    }

    private func transferPackage(at url: URL) -> Package? {
        guard let package = readPackage(at: url), package.manifest.isInstallable,
            (package.manifest.artwork == nil) == (package.item.artworkURL == nil)
        else { return nil }
        return package
    }

    private func completeTransferItem(at url: URL) -> Item? {
        guard let item = transferPackage(at: url)?.item,
            Self.hasMediaBytes(item.audioURL), item.artworkURL.map(Self.hasMediaBytes) != false
        else { return nil }
        return item
    }

    private func rootExists() throws -> Bool {
        guard root.isFileURL, root.path == root.standardizedFileURL.path else { throw MutationError.invalidRoot }
        guard let type = try fileType(at: root) else { return false }
        guard type == .typeDirectory else { throw MutationError.invalidRoot }
        return true
    }

    private func fileType(at url: URL) throws -> FileAttributeType? {
        do {
            return try FileManager.default.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func readPackage(at url: URL) -> Package? {
        let name = url.lastPathComponent
        guard let id = UUID(uuidString: name), name == Self.packageName(for: id),
            let properties = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
            properties.isDirectory == true, properties.isSymbolicLink == false,
            let manifestURL = regularFile(named: Self.manifestFilename, in: url, extensions: ["json"]),
            let data = try? Data(contentsOf: manifestURL),
            let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
            manifest.isValid,
            let audioURL = regularFile(named: manifest.audio, in: url, extensions: Self.audioExtensions)
        else { return nil }

        let artworkURL = manifest.artwork.flatMap {
            regularFile(named: $0, in: url, extensions: Self.artworkExtensions)
        }
        let item = Item(
            id: id,
            title: manifest.title,
            audioURL: audioURL,
            artworkURL: artworkURL,
            bundledFilename: manifest.bundledFilename
        )
        return Package(item: item, manifest: manifest)
    }

    private func regularFile(named name: String, in directory: URL, extensions: Set<String>) -> URL? {
        guard Self.isMediaFilename(name, extensions: extensions) else { return nil }
        let url = directory.appendingPathComponent(name, isDirectory: false)
        guard let properties = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
            properties.isRegularFile == true, properties.isSymbolicLink == false
        else { return nil }
        return url
    }

    private static func isBasename(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && name.rangeOfCharacter(from: invalidBasenameCharacters) == nil
    }

    private static func isMediaFilename(_ name: String, extensions: Set<String>) -> Bool {
        isBasename(name) && extensions.contains((name as NSString).pathExtension.lowercased())
    }

    private static func hasMediaBytes(_ url: URL) -> Bool {
        ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 0
    }

    private static func mediaMatches(_ item: Item, descriptor: TransferDescriptor) throws -> Bool {
        guard try matchesFingerprint(at: item.audioURL, descriptor.audio) else { return false }
        if let artwork = item.artworkURL, let expected = descriptor.artwork {
            return try matchesFingerprint(at: artwork, expected)
        }
        return item.artworkURL == nil && descriptor.artwork == nil
    }

    private static func matchesFingerprint(at url: URL, _ expected: FileFingerprint) throws -> Bool {
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, UInt64(exactly: size) == expected.byteCount else { return false }
        return try FileFingerprint(contentsOf: url) == expected
    }
}
