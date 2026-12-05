//
//  ActivitySelectionStore.swift
//  ScreenTimeAppIOS
//

import FamilyControls
import Foundation

final class ActivitySelectionStore {
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = UserDefaults(suiteName: ScreenTimeIdentifiers.appGroupIdentifier)) {
        self.defaults = defaults
    }

    func load() -> FamilyActivitySelection {
        guard let data = defaults?.data(forKey: ScreenTimeIdentifiers.activitySelectionKey) else {
            return FamilyActivitySelection()
        }

        do {
            return try JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        } catch {
            print("Failed to load saved activity selection: \(error)")
            defaults?.removeObject(forKey: ScreenTimeIdentifiers.activitySelectionKey)
            return FamilyActivitySelection()
        }
    }

    func save(_ selection: FamilyActivitySelection) {
        do {
            let data = try JSONEncoder().encode(selection)
            defaults?.set(data, forKey: ScreenTimeIdentifiers.activitySelectionKey)
        } catch {
            print("Failed to save activity selection: \(error)")
        }
    }
}
