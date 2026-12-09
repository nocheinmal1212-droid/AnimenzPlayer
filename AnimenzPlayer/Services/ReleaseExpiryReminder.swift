import Foundation

enum ReleaseExpiryReminder {
    static func shouldShow(
        expirationDate: Date?,
        now: Date,
        dismissedAt: Date?,
        calendar: Calendar = .current
    ) -> Bool {
        guard let expirationDate else { return false }
        let remaining = expirationDate.timeIntervalSince(now)
        guard remaining > 0, remaining <= 48 * 60 * 60 else { return false }
        return dismissedAt.map { !calendar.isDate($0, inSameDayAs: now) } ?? true
    }

    static func deadline(
        for expirationDate: Date,
        now: Date,
        calendar: Calendar = .current,
        locale: Locale = .current
    ) -> String {
        let days =
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(for: now),
                to: calendar.startOfDay(for: expirationDate)
            ).day ?? 0

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.timeStyle = .short
        let time = formatter.string(from: expirationDate)

        let relative = RelativeDateTimeFormatter()
        relative.locale = locale
        relative.dateTimeStyle = .named
        let offset = DateComponents(day: days)
        let relativeDay = relative.localizedString(from: offset)
        relative.dateTimeStyle = .numeric
        if relativeDay != relative.localizedString(from: offset) {
            return String(localized: "\(relativeDay) at \(time)")
        }

        formatter.setLocalizedDateFormatFromTemplate("EEEE")
        let weekday = formatter.string(from: expirationDate)
        return String(localized: "\(weekday) at \(time)")
    }
}
