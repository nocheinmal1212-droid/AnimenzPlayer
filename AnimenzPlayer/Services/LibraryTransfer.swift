import CryptoKit
import Foundation

extension RuntimeLibrary {
    nonisolated struct TransferDescriptor: Codable, Sendable {
        static let currentVersion = 1

        let version: Int
        let id: UUID
        let manifest: Manifest
        let audio: FileFingerprint
        let artwork: FileFingerprint?

        var isValid: Bool {
            version == Self.currentVersion && manifest.isInstallable && audio.isValid && artwork?.isValid != false
                && (manifest.artwork == nil) == (artwork == nil)
        }
    }

    nonisolated struct FileFingerprint: Codable, Equatable, Sendable {
        let byteCount: UInt64
        let sha256: Data

        var isValid: Bool { byteCount > 0 && sha256.count == SHA256.Digest.byteCount }

        init(contentsOf url: URL) throws {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }

            var count: UInt64 = 0
            var hash = SHA256()
            while true {
                try Task.checkCancellation()
                guard let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty else { break }
                count += UInt64(chunk.count)
                hash.update(data: chunk)
            }

            byteCount = count
            sha256 = Data(hash.finalize())
        }
    }

    nonisolated struct TransferSource: Sendable {
        let descriptor: TransferDescriptor
        let audioURL: URL
        let artworkURL: URL?
    }

    nonisolated enum TransferReceipt: Equatable, Sendable {
        case installed
        case alreadyPresent
    }

    nonisolated enum TransferError: Error, Equatable {
        case unavailableItem
        case invalidDescriptor
        case damagedMedia
    }
}
