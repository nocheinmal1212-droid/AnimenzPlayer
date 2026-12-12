#if os(macOS)
import Foundation

nonisolated struct TransferMediaServer: Sendable {
    let library: RuntimeLibrary

    private typealias Wire = TransferMediaProtocol

    @concurrent
    func respond(to request: TransferMediaProtocol.Request) async -> TransferReply {
        guard request.isValid else { return message(.init(status: .rejected)) }

        do {
            if request.action == .catalog {
                let ids = try library.transferItemIDs(after: request.after, limit: Wire.pageSize)
                return message(.init(status: .ok, ids: ids))
            }
            guard let item = request.item else { return message(.init(status: .rejected)) }
            if request.action == .descriptor {
                let source = try library.exportForTransfer(id: item)
                return message(.init(status: .ok, descriptor: source.descriptor))
            }
            let media = try library.openTransferMedia(id: item, artwork: request.action == .artwork)
            return .file(media.file, byteCount: media.byteCount)
        } catch {
            return message(.init(status: .unavailable))
        }
    }

    private func message(_ response: Wire.Response) -> TransferReply {
        let data = Wire.encodeResponse(response)
        guard data.count <= TransferFrame.maximumPayload else {
            return .message(Wire.encodeResponse(.init(status: .unavailable)))
        }
        return .message(data)
    }
}
#endif
