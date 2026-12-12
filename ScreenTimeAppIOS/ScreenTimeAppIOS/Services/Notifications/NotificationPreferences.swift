//
//  NotificationPreferences.swift
//  ScreenTimeAppIOS
//

import Foundation

enum NotificationPreferences {
    static let focusRequestsKey = "notifications.focusRequestsEnabled"
    static let pomodoroTimerKey = "notifications.pomodoroTimerEnabled"

    private static let defaults = UserDefaults.standard

    static var focusRequestsEnabled: Bool {
        get { storedValue(forKey: focusRequestsKey) }
        set { defaults.set(newValue, forKey: focusRequestsKey) }
    }

    static var pomodoroTimerEnabled: Bool {
        get { storedValue(forKey: pomodoroTimerKey) }
        set { defaults.set(newValue, forKey: pomodoroTimerKey) }
    }

    private static func storedValue(forKey key: String) -> Bool {
        guard defaults.object(forKey: key) != nil else {
            return true
        }

        return defaults.bool(forKey: key)
    }
}
