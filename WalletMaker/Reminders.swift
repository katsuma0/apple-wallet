import Foundation
import UserNotifications
import PassCore

/// A heads-up the day before a pass expires.
enum Reminders {
    private static func identifier(_ id: UUID) -> String { "expiry-\(id.uuidString)" }

    static func askPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func sync(_ design: PassDesign) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier(design.id)])
        guard design.expiryReminder == true, let expiry = design.expirationDate else { return }
        let fireDate = expiry.addingTimeInterval(-24 * 60 * 60)
        guard fireDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(design.title) expires tomorrow"
        content.body = "Use it before it's gone."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: identifier(design.id), content: content, trigger: trigger))
    }

    static func cancel(_ id: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier(id)])
    }
}
