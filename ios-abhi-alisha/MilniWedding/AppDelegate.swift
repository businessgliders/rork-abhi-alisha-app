import UIKit
import UserNotifications

/// Receives the push token and notification taps, which SwiftUI has no direct hook for.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        PushRegistrar.shared.applicationDidLaunch()
        WatchBridge.shared.activate()
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        PushRegistrar.shared.didRegister(tokenData: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        print("[Push] registration unavailable on this device")
    }

    // The completion-handler forms are used on purpose. The `async` forms finish on a
    // background thread, and UIKit aborts the app when a notification tap is completed
    // off the main thread — which is exactly the crash build 3 had.

    /// A note that arrives while the app is open still shows as a banner, except a chat
    /// message for the conversation already on screen, which simply appears in place.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let conversationID = DeepLinkRouter.conversationIDValue(in: notification.request.content.userInfo)
        let isChat = DeepLinkRouter.opensValue(in: notification.request.content.userInfo) == "chat"
        let weddingID = DeepLinkRouter.weddingIDValue(in: notification.request.content.userInfo)
        let finish = PresentationCompletion(completionHandler)
        Self.onMainThread {
            // Anything that isn't a chat message is an announcement: fetch it so the
            // feed and its unread dot are current straight away.
            if !isChat, conversationID == nil {
                Task { await NotificationsStore.shared.refresh() }
            }
            // A wedding muted on this phone keeps its quiet: the feed still refreshes,
            // but nothing is shown over whatever is on screen.
            // The Settings switches for announcements and chat keep the same quiet.
            let isAnnouncement = !isChat && conversationID == nil
            if (isAnnouncement && !NotificationPrefs.announcements) || (isChat && !NotificationPrefs.chat) {
                finish.call([])
                return
            }
            if let weddingID, WeddingMute.isMuted(weddingID) {
                finish.call([])
                return
            }
            if let conversationID,
               let id = UUID(uuidString: conversationID),
               ChatStore.shared.activeThreadID == id {
                finish.call([.list])
                return
            }
            finish.call([.banner, .list, .sound])
        }
    }

    /// Tapping an announcement opens the screen its `screen` names (with `event_id` for a
    /// celebration); no screen, or "notifications"/"announcements", opens the
    /// Announcements chat. Both values are read defensively, so a missing or mangled
    /// payload can never crash: an unknown celebration simply leaves Schedule on whatever
    /// is on now, and the landing waits for the app to load. The landing is recorded
    /// first, then the system is told the tap is handled.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        let screen = DeepLinkRouter.screenValue(in: userInfo)
        let eventID = DeepLinkRouter.eventIDValue(in: userInfo)
        let conversationID = DeepLinkRouter.conversationIDValue(in: userInfo)
        let opens = DeepLinkRouter.opensValue(in: userInfo)
        let weddingID = DeepLinkRouter.weddingIDValue(in: userInfo)
        let isChat = opens == "chat"
        let isAnnouncement = opens == "announcements" || opens == "announcement"
        let finish = TapCompletion(completionHandler)
        Self.onMainThread {
            // Sent from another of my weddings: switch to it first, then open the screen.
            if let weddingID, weddingID != WeddingContext.shared.weddingID.lowercased() {
                finish.call()
                Task {
                    await WeddingContext.shared.prepareForPush(weddingID: weddingID)
                    try? await Task.sleep(for: .milliseconds(900))
                    Self.route(screen: screen, eventID: eventID, conversationID: conversationID, isChat: isChat, isAnnouncement: isAnnouncement)
                }
                return
            }
            Self.route(screen: screen, eventID: eventID, conversationID: conversationID, isChat: isChat, isAnnouncement: isAnnouncement)
            finish.call()
        }
    }

    private static func route(screen: String?, eventID: String?, conversationID: String?, isChat: Bool, isAnnouncement: Bool) {
        do {
            // A new announcement brings the feed up to date on its way in.
            Task { await NotificationsStore.shared.refresh() }
            // An older announcement marked only `"opens": "announcements"` opens the feed.
            if isAnnouncement, screen?.nonEmpty == nil {
                DeepLinkRouter.shared.pendingAnnouncements = true
                DeepLinkRouter.shared.open(.tab(.chat))
                return
            }
            // A chat message ("opens": "chat") opens its conversation's thread. Without a
            // readable conversation it still lands on the Chat list, never somewhere else.
            if !isAnnouncement, isChat || conversationID != nil {
                DeepLinkRouter.shared.pendingConversationID = conversationID.flatMap { UUID(uuidString: $0) }
                DeepLinkRouter.shared.open(.tab(.chat))
                return
            }
            DeepLinkRouter.shared.open(DeepLinkRouter.landing(forScreen: screen, eventID: eventID))
        }
    }

    /// Runs straight away when already on the main thread (a cold-start tap), otherwise
    /// hops there first.
    private nonisolated static func onMainThread(_ work: @escaping @MainActor @Sendable () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            DispatchQueue.main.async { MainActor.assumeIsolated { work() } }
        }
    }
}

/// Carries the system's completion handler to the main thread. The system hands it over
/// without a Sendable annotation; it is only ever called once, on the main thread.
private nonisolated final class TapCompletion: @unchecked Sendable {
    private let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    func call() { handler() }
}

private nonisolated final class PresentationCompletion: @unchecked Sendable {
    private let handler: (UNNotificationPresentationOptions) -> Void
    init(_ handler: @escaping (UNNotificationPresentationOptions) -> Void) { self.handler = handler }
    func call(_ options: UNNotificationPresentationOptions) { handler(options) }
}
