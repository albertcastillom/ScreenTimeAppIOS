//
//  PomodoroNotificationScheduler.swift
//  ScreenTimeAppIOS
//

import OSLog
import UserNotifications

@MainActor
protocol PomodoroNotificationScheduling: AnyObject {
  func scheduleCompletion(for state: PomodoroState, at endDate: Date)
  func cancelAll()
}

@MainActor
final class PomodoroNotificationScheduler: PomodoroNotificationScheduling {
  static let notificationIdentifier = "pomodoro.phaseCompletion"

  private let center: UNUserNotificationCenter
  private var schedulingTask: Task<Void, Never>?
  private let logger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "ScreenTimeAppIOS",
    category: "PomodoroNotifications"
  )

  init(center: UNUserNotificationCenter? = nil) {
    self.center = center ?? .current()
  }

  func scheduleCompletion(for state: PomodoroState, at endDate: Date) {
    guard NotificationPreferences.pomodoroTimerEnabled else {
      cancelAll()
      return
    }

    guard let message = message(for: state) else {
      return
    }

    schedulingTask?.cancel()
    removeExistingNotifications()

    let delay = endDate.timeIntervalSinceNow
    guard delay > 0 else {
      return
    }

    let content = UNMutableNotificationContent()
    content.title = message.title
    content.body = message.body
    content.sound = .default
    content.userInfo = ["source": "pomodoro"]

    let trigger = UNTimeIntervalNotificationTrigger(
      timeInterval: max(1, delay),
      repeats: false
    )
    let request = UNNotificationRequest(
      identifier: Self.notificationIdentifier,
      content: content,
      trigger: trigger
    )

    schedulingTask = Task { [weak self] in
      guard let self, !Task.isCancelled else {
        return
      }

      do {
        var settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
          _ = try await center.requestAuthorization(
            options: [.alert, .badge, .sound]
          )
          settings = await center.notificationSettings()
        }

        guard Self.canDeliverNotifications(settings.authorizationStatus) else {
          return
        }

        try await center.add(request)

        // Stop can be tapped while the asynchronous add is in flight.
        // Remove the request if that happened so no stale alert is delivered.
        if Task.isCancelled {
          removeExistingNotifications()
        }
      } catch {
        logger.error(
          "Could not schedule Pomodoro notification: \(String(describing: error), privacy: .public)"
        )
      }
    }
  }

  func cancelAll() {
    schedulingTask?.cancel()
    schedulingTask = nil
    removeExistingNotifications()
  }

  private func removeExistingNotifications() {
    let identifiers = [Self.notificationIdentifier]
    center.removePendingNotificationRequests(withIdentifiers: identifiers)
    center.removeDeliveredNotifications(withIdentifiers: identifiers)
  }

  private func message(for state: PomodoroState) -> (title: String, body: String)? {
    switch state {
    case .focusing:
      ("Focus complete", "Start your break when you're ready.")
    case .resting:
      ("Break complete", "Ready for another focus session?")
    case .idle, .focusComplete, .restComplete:
      nil
    }
  }

  private static func canDeliverNotifications(
    _ status: UNAuthorizationStatus
  ) -> Bool {
    switch status {
    case .authorized, .provisional, .ephemeral:
      true
    case .denied, .notDetermined:
      false
    @unknown default:
      false
    }
  }
}
