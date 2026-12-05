//
//  BlockingSessionState.swift
//  Shared
//

import Foundation

struct BlockingSessionState {
    let isBlocking: Bool
    let sessionEndDate: Date?
    let focusSessionID: UUID?
    let activeSessionSourceRawValue: String?
}
