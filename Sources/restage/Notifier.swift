import Foundation
import UserNotifications

private let actionIdentifier: String = "restage.action"

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    struct Action {
        let title: String
        let perform: @MainActor () -> Void
    }

    static let shared = Notifier()

    static var isAvailable: Bool { LaunchContext.isInsideAppBundle }

    private var actions: [String: Action] = [:]
    private var categories: Set<UNNotificationCategory> = []

    @discardableResult
    func post(title: String, body: String, action: Action? = nil, thread: String? = nil) -> String {
        let center: UNUserNotificationCenter = UNUserNotificationCenter.current()
        center.delegate = self

        let identifier: String = UUID().uuidString
        var categoryID: String?
        if let action {
            let category: String = actionIdentifier + "." + action.title
            let button = UNNotificationAction(
                identifier: actionIdentifier, title: action.title, options: [.foreground])
            categories.insert(
                UNNotificationCategory(
                    identifier: category, actions: [button], intentIdentifiers: []))
            center.setNotificationCategories(categories)
            categoryID = category
            actions[identifier] = action
        }
        let chosenCategory: String? = categoryID

        Self.authorizeAndDeliver(
            identifier: identifier, title: title, body: body, categoryID: chosenCategory,
            thread: thread)
        return identifier
    }

    func remove(_ identifier: String) {
        actions[identifier] = nil
        let center: UNUserNotificationCenter = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    func removeDelivered(thread: String) {
        Self.clearDelivered(thread: thread)
    }

    private nonisolated static func clearDelivered(thread: String) {
        UNUserNotificationCenter.current().getDeliveredNotifications { delivered in
            let identifiers: [String] = delivered
                .filter { $0.request.content.threadIdentifier == thread }
                .map(\.request.identifier)
            guard !identifiers.isEmpty else { return }
            UNUserNotificationCenter.current().removeDeliveredNotifications(
                withIdentifiers: identifiers)
        }
    }

    private nonisolated static func authorizeAndDeliver(
        identifier: String, title: String, body: String, categoryID: String?, thread: String?
    ) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) {
            granted, error in
            if let error {
                report("authorization failed", title: title, error: error)
                return
            }
            guard granted else {
                report("authorization denied", title: title, error: nil)
                return
            }
            deliver(
                identifier: identifier, title: title, body: body, categoryID: categoryID,
                thread: thread)
        }
    }

    private nonisolated static func deliver(
        identifier: String, title: String, body: String, categoryID: String?, thread: String?
    ) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if let categoryID { content.categoryIdentifier = categoryID }
        if let thread { content.threadIdentifier = thread }
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { error in
            guard let error else { return }
            report("posting failed", title: title, error: error)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier: String = response.notification.request.identifier
        let chosen: Bool = response.actionIdentifier == actionIdentifier
        Task { @MainActor in
            self.respond(to: identifier, chosen: chosen)
        }
        completionHandler()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions)
            -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    private func respond(to identifier: String, chosen: Bool) {
        let action: Action? = actions.removeValue(forKey: identifier)
        guard chosen, let action else { return }
        action.perform()
    }

    private nonisolated static func report(_ reason: String, title: String, error: Error?) {
        let detail: String = error.map { " error=\($0)" } ?? ""
        let line: String = "notification \(reason): title=\(title)\(detail). "
            + "Check notification permission for restage in System Settings.\n"
        FileHandle.standardError.write(Data(line.utf8))
    }
}
