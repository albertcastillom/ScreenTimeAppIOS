//
//  PushNotificationManager.swift
//  ScreenTimeAppIOS
//

import OSLog
import UIKit
import UserNotifications

@MainActor
final class PushNotificationManager {
    static let shared = PushNotificationManager()

    private static let storedDeviceTokenKey = "notifications.apnsDeviceToken"

    private(set) var deviceToken: String?
    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    private(set) var registrationError: String?
    private(set) var pendingFocusRequestID: UUID?

    private var hasStartedRegistration = false
    private let service: any PushTokenServicing
    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "ScreenTimeAppIOS",
        category: "PushNotifications"
    )

    private init(service: (any PushTokenServicing)? = nil) {
        self.service = service ?? PushTokenService()
        self.deviceToken = UserDefaults.standard.string(forKey: Self.storedDeviceTokenKey)
    }

    /// Requests visible-notification permission when needed and registers this
    /// installation with APNs. Calling this more than once per launch is safe.
    func registerForPushNotifications() async {
        guard NotificationPreferences.focusRequestsEnabled else {
            await unregisterCurrentDevice()
            return
        }

        if hasStartedRegistration {
            if let deviceToken {
                await upload(deviceToken)
            }
            return
        }

        hasStartedRegistration = true
        registrationError = nil

        let center = UNUserNotificationCenter.current()
        var settings = await center.notificationSettings()
        authorizationStatus = settings.authorizationStatus

        if settings.authorizationStatus == .notDetermined {
            do {
                _ = try await center.requestAuthorization(options: [.alert, .badge, .sound])
                settings = await center.notificationSettings()
                authorizationStatus = settings.authorizationStatus
            } catch {
                registrationError = "Notification permission could not be requested."
                logger.error("Notification authorization failed: \(String(describing: error), privacy: .public)")
                return
            }
        }

        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            UIApplication.shared.registerForRemoteNotifications()
        case .denied:
            logger.info("Notification authorization is denied")
        case .notDetermined:
            logger.info("Notification authorization is still undetermined")
        @unknown default:
            logger.warning("Unknown notification authorization status")
        }
    }

    func didRegisterForRemoteNotifications(withDeviceToken data: Data) {
        let token = data.map { String(format: "%02x", $0) }.joined()
        deviceToken = token
        UserDefaults.standard.set(token, forKey: Self.storedDeviceTokenKey)
        registrationError = nil
        logger.info("Registered with APNs")

        Task {
            if NotificationPreferences.focusRequestsEnabled {
                await upload(token)
            } else {
                await unregisterCurrentDevice()
            }
        }
    }

    func didFailToRegisterForRemoteNotifications(with error: Error) {
        registrationError = "This device could not register for push notifications."
        logger.error("APNs registration failed: \(String(describing: error), privacy: .public)")
    }

    func handleNotificationResponse(_ response: UNNotificationResponse) {
        guard NotificationPreferences.focusRequestsEnabled else {
            return
        }

        let userInfo = response.notification.request.content.userInfo

        guard let rawRequestID = userInfo["request_id"] as? String,
              let requestID = UUID(uuidString: rawRequestID) else {
            return
        }

        pendingFocusRequestID = requestID
        logger.info("Received a focus-request notification response")
    }

    /// Removes this installation from the signed-in account before sign-out.
    func unregisterCurrentDevice() async {
        guard let deviceToken else {
            hasStartedRegistration = false
            UIApplication.shared.unregisterForRemoteNotifications()
            return
        }

        do {
            try await service.deletePushToken(deviceToken)
            self.deviceToken = nil
            UserDefaults.standard.removeObject(forKey: Self.storedDeviceTokenKey)
            logger.info("Removed APNs token from the signed-in account")
        } catch {
            logger.error("Could not remove APNs token: \(String(describing: error), privacy: .public)")
        }

        hasStartedRegistration = false
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    func setFocusRequestNotificationsEnabled(_ isEnabled: Bool) async {
        NotificationPreferences.focusRequestsEnabled = isEnabled

        if isEnabled {
            await registerForPushNotifications()
        } else {
            await unregisterCurrentDevice()
        }
    }

    private func upload(_ deviceToken: String) async {
        guard NotificationPreferences.focusRequestsEnabled else {
            return
        }

        guard let bundleID = Bundle.main.bundleIdentifier else {
            registrationError = "The app bundle identifier is unavailable."
            return
        }

        do {
            try await service.registerPushToken(
                deviceToken,
                environment: Self.apnsEnvironment,
                bundleID: bundleID
            )
            registrationError = nil
            logger.info("Saved APNs token for the signed-in account")
        } catch {
            registrationError = "Push notifications could not be connected to this account."
            logger.error("Could not save APNs token: \(String(describing: error), privacy: .public)")
        }
    }

    private static var apnsEnvironment: String {
#if DEBUG
        "sandbox"
#else
        "production"
#endif
    }
}
