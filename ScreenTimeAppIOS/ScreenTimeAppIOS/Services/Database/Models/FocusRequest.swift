import Foundation

nonisolated enum FocusRequestStatus: String, Codable {
    case pending
    case accepted
    case declined
    case activated
    case completed
    case completedEarly = "completed_early"
    case cancelled
    case expired
    case failed
}

nonisolated struct FocusRequest: Codable, Identifiable, Equatable {
    let id: UUID
    let requesterID: UUID
    let approverID: UUID
    let durationMinutes: Int
    var goal: String?
    var status: FocusRequestStatus
    var createdAt: Date?
    var respondedAt: Date?
    var activatedAt: Date?
    var endsAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case requesterID = "requester_id"
        case approverID = "approver_id"
        case durationMinutes = "duration_minutes"
        case goal
        case status
        case createdAt = "created_at"
        case respondedAt = "responded_at"
        case activatedAt = "activated_at"
        case endsAt = "ends_at"
    }
}
