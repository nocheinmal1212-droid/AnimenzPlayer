import Foundation
import XCTest
@testable import AnimenzPlayer

@MainActor
final class TransferPairingTests: XCTestCase {
    private typealias Wire = TransferPairingProtocol

    func testInvitationRoundTripsTheCompletePinAndSecret() async throws {
        let invitation = makeInvitation()
        XCTAssertEqual(Wire.Invitation(code: "\n \(invitation.code) \n"), invitation)
        XCTAssertNil(Wire.Invitation(code: String(invitation.code.dropLast())))
        XCTAssertNil(Wire.Invitation(code: invitation.code.replacingOccurrences(of: "ANIMENZ1-", with: "ANIMENZ2-")))
    }

    #if os(macOS)
    func testPairingIssuesOneCredentialAndAllowsTheSameAttemptToRetry() async throws {
        let invitation = makeInvitation()
        let now = ContinuousClock.now
        var authority = Wire.Authority()
        authority.advertise(invitation, now: now)
        let attempt = Data(repeating: 3, count: Wire.secretLength)
        let request = Wire.Request(action: .pair, secret: invitation.secret, attempt: attempt)
        var saved: [Data] = []

        let response = try authority.respond(to: request, now: now) { saved.append($0) }
        let credential = try XCTUnwrap(response.credential)
        XCTAssertEqual(response.status, .paired)
        XCTAssertEqual(credential.count, Wire.secretLength)
        XCTAssertNotEqual(credential, invitation.secret)
        XCTAssertEqual(try authority.respond(to: request, now: now) { saved.append($0) }, response)

        var secondPhone = request
        secondPhone.attempt = Data(repeating: 4, count: Wire.secretLength)
        XCTAssertEqual(try authority.respond(to: secondPhone, now: now) { saved.append($0) }.status, .rejected)
        XCTAssertEqual(saved, [credential])

        var restarted = Wire.Authority(credential: credential)
        let authenticate = Wire.Request(action: .authenticate, secret: credential)
        XCTAssertEqual(try restarted.respond(to: authenticate, now: now) { _ in XCTFail("Unexpected write") }.status, .authenticated)
        restarted.revoke()
        XCTAssertEqual(try restarted.respond(to: authenticate, now: now) { _ in XCTFail("Unexpected write") }.status, .rejected)
    }

    func testWrongExpiredAndUnsupportedInvitationsCannotWriteCredentials() async throws {
        let invitation = makeInvitation()
        let now = ContinuousClock.now
        var authority = Wire.Authority()
        authority.advertise(invitation, now: now)
        let attempt = Data(repeating: 3, count: Wire.secretLength)
        let request = Wire.Request(action: .pair, secret: invitation.secret, attempt: attempt)
        let wrongSecret = Wire.Request(action: .pair, secret: invitation.fingerprint, attempt: attempt)
        var wrongVersion = request
        wrongVersion.version += 1
        for invalid in [wrongSecret, wrongVersion] {
            XCTAssertEqual(try authority.respond(to: invalid, now: now) { _ in XCTFail("Unexpected write") }.status, .rejected)
        }
        let expired = now.advanced(by: Wire.invitationLifetime)
        XCTAssertEqual(try authority.respond(to: request, now: expired) { _ in XCTFail("Unexpected write") }.status, .rejected)
        XCTAssertNil(authority.credential)
    }

    func testFailedStorageKeepsThePreviousCredentialAndAllowsRetry() async throws {
        let invitation = makeInvitation()
        let now = ContinuousClock.now
        let previous = Data(repeating: 4, count: Wire.secretLength)
        var authority = Wire.Authority(credential: previous)
        authority.advertise(invitation, now: now)
        let request = Wire.Request(action: .pair, secret: invitation.secret, attempt: Data(repeating: 3, count: Wire.secretLength))
        struct StorageError: Error {}
        XCTAssertThrowsError(try authority.respond(to: request, now: now) { _ in throw StorageError() })
        XCTAssertEqual(authority.credential, previous)
        XCTAssertEqual(try authority.respond(to: request, now: now) { _ in }.status, .paired)
        XCTAssertNotEqual(authority.credential, previous)
    }
    #endif

    private func makeInvitation() -> Wire.Invitation {
        Wire.Invitation(fingerprint: Data(repeating: 1, count: 32), secret: Data(repeating: 2, count: Wire.secretLength))
    }
}
