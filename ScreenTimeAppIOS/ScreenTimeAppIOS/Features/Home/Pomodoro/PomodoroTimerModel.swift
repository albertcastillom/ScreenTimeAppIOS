//
//  PomodoroTimerModel.swift
//  ScreenTimeAppIOS
//
//  Created by Albert Castillo on 12/5/26.
//

import Foundation
import Observation

enum PomodoroPreset: String, CaseIterable, Identifiable, Codable {
  case short
  case long

  var id: Self { self }

  var focusMinutes: Int {
    switch self {
    case .short: 25
    case .long: 50
    }
  }

  var breakMinutes: Int {
    switch self {
    case .short: 5
    case .long: 10
    }
  }
  var title: String {
    "\(focusMinutes) focus · \(breakMinutes) break"
  }
}

enum PomodoroState: String, Codable {
  case idle
  case focusing
  case focusComplete
  case resting
  case restComplete
}

@MainActor
@Observable
final class PomodoroTimerModel {
  private(set) var selectedPreset: PomodoroPreset
  private(set) var state: PomodoroState = .idle
  private(set) var phaseStartedAt: Date?
  private(set) var phaseEndDate: Date?
  private(set) var cycleNumber = 0

  @ObservationIgnored
  private let stateStore: PomodoroStateStore

  @ObservationIgnored
  private let notificationScheduler: any PomodoroNotificationScheduling

  @ObservationIgnored
  private var transitionTask: Task<Void, Never>?

  @ObservationIgnored
  private let now: () -> Date

  init(
    selectedPreset: PomodoroPreset = .short,
    stateStore: PomodoroStateStore? = nil,
    notificationScheduler: (any PomodoroNotificationScheduling)? = nil,
    now: @escaping () -> Date = Date.init
  ) {
    self.selectedPreset = selectedPreset
    self.stateStore = stateStore ?? PomodoroStateStore()
    self.notificationScheduler =
      notificationScheduler ?? PomodoroNotificationScheduler()
    self.now = now

    restoreState()
  }

  var isSessionActive: Bool {
    state != .idle
  }

  var isCountingDown: Bool {
    state == .focusing || state == .resting
  }

  var phaseTitle: String {
    switch state {
    case .idle:
      "Ready"
    case .focusing:
      "Focus"
    case .focusComplete:
      "Focus Complete"
    case .resting:
      "Break"
    case .restComplete:
      "Break Complete"
    }
  }

  func selectPreset(_ preset: PomodoroPreset) {
    guard state == .idle else {
      return
    }

    selectedPreset = preset
    saveState()
  }

  func start() {
    guard state == .idle || state == .restComplete else {
      return
    }

    let startDate = now()

    if state == .idle {
      cycleNumber = 1
    } else {
      cycleNumber += 1
    }

    state = .focusing
    phaseStartedAt = startDate
    let endDate = startDate.addingTimeInterval(
      seconds(for: selectedPreset.focusMinutes)
    )
    phaseEndDate = endDate

    saveState()
    scheduleNextTransition()
    notificationScheduler.scheduleCompletion(for: state, at: endDate)
  }

  func startBreak() {
    guard state == .focusComplete else {
      return
    }

    let startDate = now()

    state = .resting
    phaseStartedAt = startDate
    let endDate = startDate.addingTimeInterval(
      seconds(for: selectedPreset.breakMinutes)
    )
    phaseEndDate = endDate

    saveState()
    scheduleNextTransition()
    notificationScheduler.scheduleCompletion(for: state, at: endDate)
  }

  func stop() {
    transitionTask?.cancel()
    transitionTask = nil

    state = .idle
    phaseStartedAt = nil
    phaseEndDate = nil
    cycleNumber = 0

    stateStore.clear()
    notificationScheduler.cancelAll()
  }

  /// Corrects the time after foregrounding
  func reconcile(at currentDate: Date? = nil) {
    guard isCountingDown, let phaseEndDate else {
      return
    }

    let currentDate = currentDate ?? now()

    guard currentDate >= phaseEndDate else {
      scheduleNextTransition()
      return
    }

    completeCurrentPhase()
  }

  private func completeCurrentPhase() {
    transitionTask?.cancel()
    transitionTask = nil

    switch state {
    case .focusing:
      state = .focusComplete

    case .resting:
      state = .restComplete

    case .idle, .focusComplete, .restComplete:
      return
    }

    phaseStartedAt = nil
    phaseEndDate = nil
    saveState()
  }

  func remainingSeconds(at currentDate: Date? = nil) -> Int {
    guard let phaseEndDate else {
      return 0
    }

    let date = currentDate ?? now()
    return max(0, Int(ceil(phaseEndDate.timeIntervalSince(date))))
  }

  /// Returns 1 at the beginning and 0 at the end of a phase
  func remainingProgress(at currentDate: Date? = nil) -> Double {
    guard
      let phaseStartedAt,
      let phaseEndDate
    else {
      return 0
    }

    let totalDuration = phaseEndDate.timeIntervalSince(phaseStartedAt)

    guard totalDuration > 0 else {
      return 0
    }

    let date = currentDate ?? now()
    let remainingDuration = phaseEndDate.timeIntervalSince(date)

    return min(max(remainingDuration / totalDuration, 0), 1)
  }

  private func scheduleNextTransition() {
    transitionTask?.cancel()

    guard let phaseEndDate, isCountingDown else {
      transitionTask = nil
      return
    }

    let delay = max(0, phaseEndDate.timeIntervalSince(now()))
    transitionTask = Task { [weak self] in
      do {
        try await Task.sleep(for: .seconds(delay))
      } catch {
        return
      }

      guard !Task.isCancelled else {
        return
      }

      self?.reconcile()
    }
  }

  private func saveState() {
    let persistedState = PersistedPomodoroState(
      selectedPreset: selectedPreset,
      state: state,
      phaseStartedAt: phaseStartedAt,
      phaseEndDate: phaseEndDate,
      cycleNumber: cycleNumber
    )

    stateStore.save(persistedState)
  }

  private func restoreState() {
    guard let persistedState = stateStore.load() else {
      notificationScheduler.cancelAll()
      return
    }

    selectedPreset = persistedState.selectedPreset

    switch persistedState.state {
    case .idle:
      state = .idle
      phaseStartedAt = nil
      phaseEndDate = nil
      cycleNumber = 0

    case .focusing, .resting:
      guard
        let persistedStartDate = persistedState.phaseStartedAt,
        let persistedEndDate = persistedState.phaseEndDate,
        persistedEndDate > persistedStartDate
      else {
        stateStore.clear()
        notificationScheduler.cancelAll()
        return
      }

      state = persistedState.state
      phaseStartedAt = persistedStartDate
      phaseEndDate = persistedEndDate
      cycleNumber = max(1, persistedState.cycleNumber)
      reconcile()

      if isCountingDown, let phaseEndDate {
        notificationScheduler.scheduleCompletion(for: state, at: phaseEndDate)
      }

    case .focusComplete, .restComplete:
      state = persistedState.state
      phaseStartedAt = nil
      phaseEndDate = nil
      cycleNumber = max(1, persistedState.cycleNumber)
    }
  }

  private func seconds(for minutes: Int) -> TimeInterval {
    TimeInterval(minutes * 60)
  }
}
