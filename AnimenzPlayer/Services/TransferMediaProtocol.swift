import Foundation
import Network

nonisolated enum TransferMediaProtocol {
    static let version = 1
    static let pageSize = 64

    enum Failure: Error {
        case invalidResponse
        case rejected
        case itemUnavailable
    }

    nonisolated struct Request: Codable, Sendable {
        enum Action: String, Codable, Sendable {
            case catalog
            case descriptor
            case audio
            case artwork
        }

        var version = TransferMediaProtocol.version
        let credential: Data
        let action: Action
        var after: UUID?
        var item: UUID?

        var isValid: Bool {
            guard version == TransferMediaProtocol.version else { return false }
            switch action {
            case .catalog: return item == nil
            case .descriptor, .audio, .artwork: return item != nil && after == nil
            }
        }
    }

    nonisolated struct Response: Codable, Sendable {
        enum Status: String, Codable, Sendable {
            case ok
            case rejected
            case unavailable
        }

        var version = TransferMediaProtocol.version
        let status: Status
        var ids: [UUID]?
        var descriptor: RuntimeLibrary.TransferDescriptor?
    }

    static func encodeResponse(_ response: Response) -> Data {
        (try? JSONEncoder().encode(response)) ?? Data()
    }
}

@MainActor
struct TransferMediaClient {
    let endpoint: NWEndpoint
    let fingerprint: Data
    let credential: Data

    private typealias Wire = TransferMediaProtocol

    func catalog(after: UUID?) async throws -> [UUID] {
        let response = try await response(for: Wire.Request(credential: credential, action: .catalog, after: after))
        guard let ids = response.ids, response.descriptor == nil else { throw Wire.Failure.invalidResponse }
        return ids
    }

    func descriptor(id: UUID) async throws -> RuntimeLibrary.TransferDescriptor {
        let response = try await response(for: Wire.Request(credential: credential, action: .descriptor, item: id))
        guard let descriptor = response.descriptor, response.ids == nil else { throw Wire.Failure.invalidResponse }
        return descriptor
    }

    func download(id: UUID, artwork: Bool, to destination: URL, byteCount: UInt64) async throws {
        let request = Wire.Request(credential: credential, action: artwork ? .artwork : .audio, item: id)
        do {
            try await TransferConnection.download(
                JSONEncoder().encode(request), endpoint: endpoint, fingerprint: fingerprint, to: destination, byteCount: byteCount)
        } catch TransferConnection.Failure.downloadRejected(let bytes) {
            _ = try decodeResponse(bytes)
            throw Wire.Failure.invalidResponse
        }
    }

    private func response(for request: Wire.Request) async throws -> Wire.Response {
        let bytes = try await TransferConnection.request(JSONEncoder().encode(request), endpoint: endpoint, fingerprint: fingerprint)
        return try decodeResponse(bytes)
    }

    private func decodeResponse(_ bytes: Data) throws -> Wire.Response {
        let response = try JSONDecoder().decode(Wire.Response.self, from: bytes)
        guard response.version == Wire.version else { throw Wire.Failure.invalidResponse }
        switch response.status {
        case .ok: return response
        case .rejected: throw Wire.Failure.rejected
        case .unavailable: throw Wire.Failure.itemUnavailable
        }
    }
}
