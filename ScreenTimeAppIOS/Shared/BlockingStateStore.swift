//
//  BlockingStateStore.swift
//  Shared
//

import Foundation

/// Persists the blocking lifecycle shared by the app and monitor extension.
///
/// Ending device blocking and reconciling its database session are deliberately
/// separate operations. The extension marks blocking as ended but leaves the
/// session ID in place so the app can reconcile it when it next becomes active.
final class BlockingStateStore {
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = UserDefaults(suiteName: ScreenTimeIdentifiers.appGroupIdentifier)) {
        self.defaults = defaults
    }

    func loadSessionState(now: Date = Date()) -> BlockingSessionState {
        guard let defaults else {
            return BlockingSessionState(
                isBlocking: false,
                sessionEndDate: nil,
                focusSessionID: nil,
                activeSessionSourceRawValue: nil
            )
        }

        let sessionEndDate = defaults.object(forKey: ScreenTimeIdentifiers.sessionEndDateKey) as? Date
        let focusSessionID = defaults.string(forKey: ScreenTimeIdentifiers.focusSessionIDKey)
            .flatMap(UUID.init(uuidString:))
        let activeSessionSource = defaults.string(forKey: ScreenTimeIdentifiers.activeSessionSourceKey)
        let hasExpired = sessionEndDate.map { $0 <= now } ?? false

        if hasExpired {
            markBlockingEnded()
        }

        return BlockingSessionState(
            isBlocking: hasExpired ? false : defaults.bool(forKey: ScreenTimeIdentifiers.isBlockingKey),
            sessionEndDate: hasExpired ? nil : sessionEndDate,
            focusSessionID: focusSessionID,
            activeSessionSourceRawValue: activeSessionSource
        )
    }

    func markBlockingStarted(endDate: Date, sourceRawValue: String) {
        defaults?.set(true, forKey: ScreenTimeIdentifiers.isBlockingKey)
        defaults?.set(endDate, forKey: ScreenTimeIdentifiers.sessionEndDateKey)
        defaults?.set(sourceRawValue, forKey: ScreenTimeIdentifiers.activeSessionSourceKey)
    }

    /// Clears device-blocking flags while preserving database reconciliation metadata.
    func markBlockingEnded() {
        defaults?.set(false, forKey: ScreenTimeIdentifiers.isBlockingKey)
        defaults?.removeObject(forKey: ScreenTimeIdentifiers.sessionEndDateKey)
    }

    func saveFocusSessionID(_ focusSessionID: UUID?) {
        if let focusSessionID {
            defaults?.set(focusSessionID.uuidString, forKey: ScreenTimeIdentifiers.focusSessionIDKey)
        } else {
            defaults?.removeObject(forKey: ScreenTimeIdentifiers.focusSessionIDKey)
        }
    }

    /// Clears all runtime session metadata after the database session is reconciled.
    func clearReconciledSession() {
        markBlockingEnded()
        defaults?.removeObject(forKey: ScreenTimeIdentifiers.focusSessionIDKey)
        defaults?.removeObject(forKey: ScreenTimeIdentifiers.activeSessionSourceKey)
    }
}
