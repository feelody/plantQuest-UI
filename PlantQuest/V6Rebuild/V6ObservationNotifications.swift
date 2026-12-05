import Foundation
import UserNotifications

nonisolated struct V6ObservationNotificationPlan: Hashable {
    let enabled: Bool
    let reminders: [V6ObservationReminder]
}

@MainActor enum V6ObservationNotifications {
    static let preferenceKey = "plantquest.observation.notifications"
    private static let prefix = "plantquest.observation."
    private static var applied: [V6ObservationReminder]?
    private static var latest: (enabled: Bool, reminders: [V6ObservationReminder])?
    private static var running = false

    static func requestPermission() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    static func synchronize(enabled: Bool, reminders: [V6ObservationReminder]) async {
        latest = (enabled, reminders)
        guard !running else { return }
        running = true
        defer { running = false }
        while let request = latest {
            latest = nil
            await apply(enabled: request.enabled, reminders: request.reminders)
        }
    }

    private static func apply(enabled: Bool, reminders: [V6ObservationReminder]) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed = enabled && [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        let desired = allowed ? reminders : []
        guard applied != desired else { return }
        let pending = await center.pendingNotificationRequests()
        let wanted = Set(desired.map { prefix + $0.id })
        center.removePendingNotificationRequests(withIdentifiers: pending.map(\.identifier).filter {
            $0.hasPrefix(prefix) && !wanted.contains($0)
        })
        var successful = true
        for item in desired {
            let identifier = prefix + item.id
            if applied?.contains(item) == true, pending.contains(where: { $0.identifier == identifier }) { continue }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            var components = V6ObservationRhythm.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: item.date)
            components.timeZone = V6ObservationRhythm.calendar.timeZone
            let request = UNNotificationRequest(identifier: identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            do { try await center.add(request) }
            catch { successful = false }
        }
        // Failed requests are retried by the next foreground refresh.
        applied = successful ? desired : nil
    }
}
