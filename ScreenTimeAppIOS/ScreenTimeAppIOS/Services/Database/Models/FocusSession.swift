import Foundation

nonisolated enum FocusSessionSource: String, Codable {
    case local
    case friendRequest = "friend_request"
}

nonisolated enum FocusSessionStatus: String, Codable {
    case active
    case completed
    case completedEarly = "completed_early"
}

nonisolated struct FocusSession: Codable, Identifiable, Equatable {
    let id: UUID
    let userID: UUID
    let focusRequestID: UUID?
    let source: FocusSessionSource
    let status: FocusSessionStatus
    let activatedAt: Date
    let scheduledEndsAt: Date
    let endedAt: Date?
    let goal: String?

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case focusRequestID = "focus_request_id"
        case source
        case status
        case activatedAt = "activated_at"
        case scheduledEndsAt = "scheduled_ends_at"
        case endedAt = "ended_at"
        case goal
    }
}
