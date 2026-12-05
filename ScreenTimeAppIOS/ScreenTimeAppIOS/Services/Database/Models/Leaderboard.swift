import Foundation

nonisolated enum LeaderboardPeriod: String, Codable, CaseIterable {
    case week
    case month
    case allTime = "all_time"
}

nonisolated struct LeaderboardEntry: Codable, Identifiable, Equatable {
    let profileID: UUID
    let username: String
    let totalMinutes: Int
    let rank: Int

    var id: UUID { profileID }

    enum CodingKeys: String, CodingKey {
        case profileID = "profile_id"
        case username
        case totalMinutes = "total_minutes"
        case rank = "leaderboard_rank"
    }
}
