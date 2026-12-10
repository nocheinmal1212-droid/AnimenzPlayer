#if os(macOS)
import Foundation

nonisolated struct YouTubeInspection: Decodable, Equatable, Sendable {
    struct Entry: Decodable, Equatable, Sendable {
        let id: String
        let title: String?
        let channel: String?
        let thumbnail: URL?
    }

    let id: String
    let title: String
    let channel: String?
    let thumbnail: URL?
    let entries: [Entry?]?
}

/// Lists source metadata without downloading media or opening the library.
actor YouTubeInspector {
    enum Selection: Sendable {
        case video
        case playlist

        func url(in source: YouTubeSource) -> URL? {
            switch self {
            case .video: source.videoURL
            case .playlist: source.playlistURL
            }
        }

        func id(in source: YouTubeSource) -> String? {
            switch self {
            case .video: source.videoID
            case .playlist: source.playlistID
            }
        }
    }

    enum InspectionError: Error, Equatable {
        case invalidSelection
        case missingTool
        case failedToLaunch
        case sourceBlocked
        case processFailed(Int32)
        case invalidOutput
    }

    private let tool: URL?
    private let toolArguments: [String]
    private let javaScriptRuntime: URL?
    private let workRoot: URL

    init(bundle: Bundle = .main) {
        tool = bundle.url(forAuxiliaryExecutable: "yt-dlp")
        toolArguments = []
        javaScriptRuntime = bundle.url(forAuxiliaryExecutable: "deno")
        workRoot = FileManager.default.temporaryDirectory
    }

    init(tool: URL, toolArguments: [String], javaScriptRuntime: URL, workRoot: URL) {
        self.tool = tool
        self.toolArguments = toolArguments
        self.javaScriptRuntime = javaScriptRuntime
        self.workRoot = workRoot
    }

    func inspect(_ source: YouTubeSource, selecting selection: Selection) async throws -> YouTubeInspection {
        try Task.checkCancellation()
        guard let url = selection.url(in: source) else { throw InspectionError.invalidSelection }
        let files = FileManager.default
        guard let tool, let javaScriptRuntime,
            files.isExecutableFile(atPath: tool.path), files.isExecutableFile(atPath: javaScriptRuntime.path)
        else { throw InspectionError.missingTool }

        let work = workRoot.appendingPathComponent("youtube-inspection-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: work) }

        let output = work.appendingPathComponent("source.json")
        let errors = work.appendingPathComponent("stderr")
        try Data().write(to: output)
        try Data().write(to: errors)
        let stdout = try FileHandle(forWritingTo: output)
        defer { try? stdout.close() }
        let stderr = try FileHandle(forUpdating: errors)
        defer { try? stderr.close() }

        let process = Process()
        process.executableURL = tool
        process.currentDirectoryURL = work
        process.environment = [
            "PATH": "/usr/bin:/bin",
            "TMPDIR": work.path,
            "DENO_DIR": work.appendingPathComponent("deno", isDirectory: true).path,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdout
        process.standardError = stderr
        process.arguments =
            toolArguments + [
                "--ignore-config", "--no-plugin-dirs", "--no-cache-dir", "--no-remote-components",
                "--no-js-runtimes", "--js-runtimes", "deno:\(javaScriptRuntime.path)",
                "--extractor-retries", "0", "--retries", "0",
                "--abort-on-error", "--dump-single-json", "--skip-download",
            ]
        switch selection {
        case .video:
            process.arguments?.append("--no-playlist")
        case .playlist:
            process.arguments?.append(contentsOf: ["--yes-playlist", "--flat-playlist"])
        }
        process.arguments?.append(contentsOf: ["--", url.absoluteString])

        let status = try await run(process)
        try stderr.seek(toOffset: 0)
        if let prefix = try stderr.read(upToCount: 16_384) {
            let diagnostic = String(decoding: prefix, as: UTF8.self).lowercased()
            if diagnostic.contains("http error 429") || diagnostic.contains("http error 403")
                || diagnostic.contains("captcha") || diagnostic.contains("unusual traffic")
                || (diagnostic.contains("confirm you") && diagnostic.contains("not a bot"))
            {
                throw InspectionError.sourceBlocked
            }
        }
        guard status == 0 else { throw InspectionError.processFailed(status) }

        guard let metadata = try? JSONDecoder().decode(YouTubeInspection.self, from: Data(contentsOf: output, options: .mappedIfSafe)),
            metadata.id == selection.id(in: source),
            (metadata.entries != nil) == (selection == .playlist)
        else { throw InspectionError.invalidOutput }
        return metadata
    }

    private func run(_ process: Process) async throws -> Int32 {
        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, Error>) in
                process.terminationHandler = { process in
                    continuation.resume(returning: process.terminationStatus)
                }
                do {
                    try Task.checkCancellation()
                    try process.run()
                    if Task.isCancelled, process.isRunning { process.terminate() }
                } catch is CancellationError {
                    continuation.resume(throwing: CancellationError())
                } catch {
                    continuation.resume(throwing: InspectionError.failedToLaunch)
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        return status
    }
}
#endif
