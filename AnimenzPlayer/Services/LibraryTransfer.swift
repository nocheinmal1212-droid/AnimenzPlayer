import CryptoKit
import Foundation

extension RuntimeLibrary {
    struct TransferDescriptor: Codable {
        static let currentVersion = 1

        let version: Int
        let id: UUID
        let manifest: Manifest
        let audio: FileFingerprint
        let artwork: FileFingerprint?
    }

    struct FileFingerprint: Codable, Equatable {
        let byteCount: UInt64
        let sha256: Data

        var isValid: Bool { byteCount > 0 && sha256.count == SHA256.Digest.byteCount }

        init(contentsOf url: URL) throws {
            let file = try FileHandle(forReadingFrom: url)
            defer { try? file.close() }

            var count: UInt64 = 0
            var hash = SHA256()
            while let chunk = try file.read(upToCount: 1024 * 1024), !chunk.isEmpty {
                count += UInt64(chunk.count)
                hash.update(data: chunk)
            }

            byteCount = count
            sha256 = Data(hash.finalize())
        }
    }

    struct TransferSource {
        let descriptor: TransferDescriptor
        let audioURL: URL
        let artworkURL: URL?
    }

    enum TransferReceipt: Equatable {
        case installed
        case alreadyPresent
    }

    enum TransferError: Error, Equatable {
        case unavailableItem
        case invalidDescriptor
        case damagedMedia
    }
}
