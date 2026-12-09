import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class TransferNetworkTests: XCTestCase {
    func testFrameEncodesBigEndianLengthAndPayloadAtBothBounds() async throws {
        let minimum = Data([42])
        let maximum = Data(repeating: 42, count: 4096)
        let minimumFrame = try TransferFrame.encode(minimum)
        let maximumFrame = try TransferFrame.encode(maximum)

        XCTAssertEqual(minimumFrame.prefix(TransferFrame.headerSize), Data([0, 0, 0, 1]))
        XCTAssertEqual(maximumFrame.prefix(TransferFrame.headerSize), Data([0, 0, 16, 0]))
        XCTAssertEqual(minimumFrame.dropFirst(TransferFrame.headerSize), minimum)
        XCTAssertEqual(maximumFrame.dropFirst(TransferFrame.headerSize), maximum)
        XCTAssertEqual(try TransferFrame.payloadLength(minimumFrame.prefix(TransferFrame.headerSize)), 1)
        XCTAssertEqual(try TransferFrame.payloadLength(maximumFrame.prefix(TransferFrame.headerSize)), 4096)
    }

    func testFrameRejectsInvalidLengthsBeforeReadingPayload() async {
        for header in [Data([0, 0, 1]), Data([0, 0, 0, 0]), Data([0, 0, 16, 1]), Data([255, 255, 255, 255])] {
            XCTAssertThrowsError(try TransferFrame.payloadLength(header)) {
                XCTAssertEqual($0 as? TransferConnection.Failure, .invalidFrame)
            }
        }
        for payload in [Data(), Data(repeating: 42, count: 4097)] {
            XCTAssertThrowsError(try TransferFrame.encode(payload)) {
                XCTAssertEqual($0 as? TransferConnection.Failure, .invalidFrame)
            }
        }
    }
}
