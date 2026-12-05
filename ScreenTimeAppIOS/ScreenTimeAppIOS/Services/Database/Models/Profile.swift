import Foundation

nonisolated struct Profile: Codable, Identifiable, Equatable {
    let id: UUID
    var username: String
    var createdAt: Date?
    var showOnGlobalLeaderboard: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case createdAt = "created_at"
        case showOnGlobalLeaderboard = "show_on_global_leaderboard"
    }
}
