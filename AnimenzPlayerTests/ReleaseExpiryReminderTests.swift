import XCTest
@testable import AnimenzPlayer

@MainActor
final class ReleaseExpiryReminderTests: XCTestCase {
    func testReminderStartsExactly48HoursBeforeExpiry() {
        let now = Date(timeIntervalSinceReferenceDate: 500_000)
        let threshold = now.addingTimeInterval(48 * 60 * 60)

        XCTAssertFalse(
            ReleaseExpiryReminder.shouldShow(expirationDate: threshold.addingTimeInterval(1), now: now, dismissedAt: nil))
        XCTAssertTrue(ReleaseExpiryReminder.shouldShow(expirationDate: threshold, now: now, dismissedAt: nil))
        XCTAssertTrue(
            ReleaseExpiryReminder.shouldShow(expirationDate: now.addingTimeInterval(1), now: now, dismissedAt: nil))
        XCTAssertFalse(ReleaseExpiryReminder.shouldShow(expirationDate: now, now: now, dismissedAt: nil))
        XCTAssertFalse(ReleaseExpiryReminder.shouldShow(expirationDate: now.addingTimeInterval(-1), now: now, dismissedAt: nil))
        XCTAssertFalse(ReleaseExpiryReminder.shouldShow(expirationDate: nil, now: now, dismissedAt: nil))
    }

    func testDismissalLastsUntilLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let midnight = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9)))
        let dismissedAt = midnight.addingTimeInterval(-60)
        let expires = midnight.addingTimeInterval(60)

        XCTAssertFalse(
            ReleaseExpiryReminder.shouldShow(
                expirationDate: expires, now: midnight.addingTimeInterval(-1), dismissedAt: dismissedAt, calendar: calendar))
        XCTAssertTrue(
            ReleaseExpiryReminder.shouldShow(expirationDate: expires, now: midnight, dismissedAt: dismissedAt, calendar: calendar))
    }

    func testDeadlineUsesNamedDayOrFallsBackToWeekday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 17)))
        let tomorrow = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 58)))
        let thursday = tomorrow.addingTimeInterval(24 * 60 * 60)
        let locale = Locale(identifier: "en_US")

        XCTAssertTrue(
            ReleaseExpiryReminder.deadline(for: tomorrow, now: today, calendar: calendar, locale: locale)
                .hasPrefix("tomorrow at 10:58"))
        XCTAssertTrue(
            ReleaseExpiryReminder.deadline(for: thursday, now: today, calendar: calendar, locale: locale)
                .hasPrefix("Thursday at 10:58"))
    }
}
