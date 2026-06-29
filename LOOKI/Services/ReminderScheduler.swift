import Foundation
import UserNotifications

struct ReminderScheduler {
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    func schedule(for journey: Journey) {
        cancel(for: journey.id)
        guard journey.reminderSettings.isEnabled else { return }

        let weekdays = weekdays(for: journey.reminderSettings)
        for weekday in weekdays {
            var components = DateComponents()
            components.weekday = weekday
            components.hour = journey.reminderSettings.hour
            components.minute = journey.reminderSettings.minute

            let content = UNMutableNotificationContent()
            content.title = "Continue \(journey.name)"
            content.body = "Take the next photo when it feels right."
            content.sound = .default

            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            let request = UNNotificationRequest(
                identifier: "\(journey.id.uuidString)-\(weekday)",
                content: content,
                trigger: trigger
            )
            UNUserNotificationCenter.current().add(request)
        }
    }

    func cancel(for journeyID: UUID) {
        let ids = (1...7).map { "\(journeyID.uuidString)-\($0)" }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    private func weekdays(for settings: ReminderSettings) -> [Int] {
        switch settings.cadence {
        case .everyDay: Array(1...7)
        case .weekdays: [2, 3, 4, 5, 6]
        case .weekends: [1, 7]
        case .customDays: Array(settings.customWeekdays).sorted()
        }
    }
}
