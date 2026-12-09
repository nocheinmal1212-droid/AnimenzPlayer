import Foundation

/// Reads complete item packages from an app-owned directory supplied by the caller.
struct RuntimeLibrary {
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

    struct CourseMembership: Codable {
        let id: UUID
        let title: String
        let position: Int
    }

    struct Manifest: Codable {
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
    }

    private struct Package {
        let item: Item
        let course: CourseMembership?
    }

    private struct CourseEntry {
        let item: Item
        let membership: CourseMembership
    }

    private static let audioExtensions: Set<String> = ["m4a", "mp3", "aac", "wav", "flac", "aiff", "caf"]
    private static let artworkExtensions: Set<String> = ["jpg", "jpeg", "png", "webp"]
    private static let invalidBasenameCharacters = CharacterSet(charactersIn: "/\\\0")
    static let manifestFilename = "item.json"

    let root: URL

    static func packageName(for id: UUID) -> String {
        id.uuidString.lowercased()
    }

    /// Checks whether the package at an expected identifier is complete.
    func item(id: UUID) -> Item? {
        let packageURL = root.appendingPathComponent(Self.packageName(for: id), isDirectory: true)
        return readPackage(at: packageURL)?.item
    }

    /// A missing root represents an empty library. Malformed or incomplete item packages
    /// are skipped individually so usable items remain available.
    func scan() throws -> Snapshot {
        let packageURLs: [URL]
        do {
            packageURLs = try FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            )
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            return Snapshot(music: [], courses: [])
        }

        var music: [Item] = []
        var entriesByCourse: [UUID: [CourseEntry]] = [:]
        for packageURL in packageURLs {
            guard let package = readPackage(at: packageURL) else { continue }
            if let membership = package.course {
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
        return Package(item: item, course: manifest.course)
    }

    private func regularFile(named name: String, in directory: URL, extensions: Set<String>) -> URL? {
        guard Self.isBasename(name) else { return nil }
        let url = directory.appendingPathComponent(name, isDirectory: false)
        guard extensions.contains(url.pathExtension.lowercased()),
            let properties = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
            properties.isRegularFile == true, properties.isSymbolicLink == false
        else { return nil }
        return url
    }

    private static func isBasename(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && name.rangeOfCharacter(from: invalidBasenameCharacters) == nil
    }
}
