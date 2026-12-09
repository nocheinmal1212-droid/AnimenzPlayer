import Foundation

/// Pulls complete packages one at a time into the receiver's local library.
nonisolated struct TransferMediaPull: Sendable {
    enum PullError: Error, Equatable {
        case invalidCatalog
        case incomplete
    }

    private let library: RuntimeLibrary
    private let catalog: @Sendable (UUID?) async throws -> [UUID]
    private let descriptor: @Sendable (UUID) async throws -> RuntimeLibrary.TransferDescriptor
    private let download: @Sendable (UUID, Bool, URL, UInt64) async throws -> Void

    init(
        library: RuntimeLibrary,
        catalog: @escaping @Sendable (UUID?) async throws -> [UUID],
        descriptor: @escaping @Sendable (UUID) async throws -> RuntimeLibrary.TransferDescriptor,
        download: @escaping @Sendable (UUID, Bool, URL, UInt64) async throws -> Void
    ) {
        self.library = library
        self.catalog = catalog
        self.descriptor = descriptor
        self.download = download
    }

    @concurrent
    func run(onInstall: @escaping @MainActor @Sendable () -> Void) async throws {
        var cursor: UUID?
        var skippedItem = false
        while true {
            try Task.checkCancellation()
            let page = try await catalog(cursor)
            try Task.checkCancellation()
            try validatePage(page, after: cursor)

            for id in page {
                try Task.checkCancellation()
                guard !library.containsCompleteTransferItem(id: id) else { continue }
                do {
                    if case .installed = try await install(id) {
                        await onInstall()
                    }
                } catch TransferMediaProtocol.Failure.itemUnavailable {
                    skippedItem = true
                }
            }

            if page.count < TransferMediaProtocol.pageSize {
                if skippedItem { throw PullError.incomplete }
                return
            }
            cursor = page.last
        }
    }

    private func validatePage(_ page: [UUID], after cursor: UUID?) throws {
        guard page.count <= TransferMediaProtocol.pageSize else { throw PullError.invalidCatalog }
        var previous = cursor.map(RuntimeLibrary.packageName(for:))
        for id in page {
            let key = RuntimeLibrary.packageName(for: id)
            if let previous, previous >= key { throw PullError.invalidCatalog }
            previous = key
        }
    }

    private func install(_ id: UUID) async throws -> RuntimeLibrary.TransferReceipt {
        let item = try await descriptor(id)
        try Task.checkCancellation()
        guard item.id == id, item.isValid else { throw RuntimeLibrary.TransferError.invalidDescriptor }

        let stage = try library.createStagingDirectory()
        defer { try? FileManager.default.removeItem(at: stage) }
        let audio = stage.appendingPathComponent("audio", isDirectory: false)
        try await download(id, false, audio, item.audio.byteCount)
        try Task.checkCancellation()

        var artwork: URL?
        if let fingerprint = item.artwork {
            let destination = stage.appendingPathComponent("artwork", isDirectory: false)
            try await download(id, true, destination, fingerprint.byteCount)
            try Task.checkCancellation()
            artwork = destination
        }

        return try library.receiveTransfer(item, audioURL: audio, artworkURL: artwork)
    }
}
