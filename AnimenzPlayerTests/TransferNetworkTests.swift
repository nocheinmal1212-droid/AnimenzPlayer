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

    func testFilePreambleIsDistinctAndChecksDescriptorLength() async throws {
        let byteCount: UInt64 = 0x0102_0304_05
        let preamble = try TransferFileFrame.encode(byteCount)
        let marker = preamble.prefix(TransferFrame.headerSize)
        let length = preamble.dropFirst(TransferFrame.headerSize)

        XCTAssertEqual(marker, TransferFileFrame.marker)
        XCTAssertThrowsError(try TransferFrame.payloadLength(marker))
        XCTAssertEqual(length, Data([0, 0, 0, 1, 2, 3, 4, 5]))
        XCTAssertNoThrow(try TransferFileFrame.validate(length, matches: byteCount))
        XCTAssertThrowsError(try TransferFileFrame.validate(length, matches: byteCount - 1))
        XCTAssertThrowsError(try TransferFileFrame.validate(length.dropLast(), matches: byteCount))
        XCTAssertThrowsError(try TransferFileFrame.encode(0))
        XCTAssertThrowsError(try TransferFileFrame.encode(.max))
    }

    func testDownloadOutputCreatesExclusiveFilesAndDiscardsFailedOutput() async throws {
        let files = FileManager.default
        let stage = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: stage) }
        let data = Data([17, 42])

        let finishedURL = stage.appendingPathComponent("finished")
        let finished = try TransferOutput(destination: finishedURL)
        try finished.file.write(contentsOf: data)
        try finished.close(keep: true)
        XCTAssertThrowsError(try TransferOutput(destination: finishedURL))

        let symlink = stage.appendingPathComponent("symlink")
        try files.createSymbolicLink(at: symlink, withDestinationURL: finishedURL)
        XCTAssertThrowsError(try TransferOutput(destination: symlink))
        XCTAssertEqual(try Data(contentsOf: finishedURL), data)

        let partialURL = stage.appendingPathComponent("partial")
        let partial = try TransferOutput(destination: partialURL)
        try partial.file.write(contentsOf: data)
        try partial.close(keep: false)
        XCTAssertFalse(files.fileExists(atPath: partialURL.path))
    }
}
