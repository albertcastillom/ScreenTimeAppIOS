//
//  PomodoroStateStore.swift
//  ScreenTimeAppIOS
//
//  Created by Albert Castillo on 12/5/26.
//

import Foundation

struct PersistedPomodoroState: Codable {
  let selectedPreset: PomodoroPreset
  let state: PomodoroState
  let phaseStartedAt: Date?
  let phaseEndDate: Date?
  let cycleNumber: Int
}

final class PomodoroStateStore {
  private enum Keys {
    static let timerState = "pomodoro.timerState"
  }

  private let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  func load() -> PersistedPomodoroState? {
    guard let data = defaults.data(forKey: Keys.timerState) else {
      return nil
    }

    do {
      return try JSONDecoder().decode(
        PersistedPomodoroState.self,
        from: data
      )
    } catch {
      print("Failed to load Pomodoro state: \(error)")
      clear()
      return nil
    }
  }

  func save(_ state: PersistedPomodoroState) {
    do {
      let data = try JSONEncoder().encode(state)
      defaults.set(data, forKey: Keys.timerState)
    } catch {
      print("Failed to save Pomodoro state: \(error)")
    }
  }

  func clear() {
    defaults.removeObject(forKey: Keys.timerState)
  }
}
