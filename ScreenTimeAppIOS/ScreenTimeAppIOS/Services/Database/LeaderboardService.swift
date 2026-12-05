import Foundation
import Supabase

protocol LeaderboardServicing {
    func getFriendLeaderboard(period: LeaderboardPeriod) async throws -> [LeaderboardEntry]
    func getGlobalLeaderboard(period: LeaderboardPeriod, limit: Int) async throws -> [LeaderboardEntry]
}

extension LeaderboardServicing {
    func getGlobalLeaderboard(period: LeaderboardPeriod) async throws -> [LeaderboardEntry] {
        try await getGlobalLeaderboard(period: period, limit: 50)
    }
}

struct LeaderboardService: LeaderboardServicing {
    private let client: SupabaseClient

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
    }

    func getFriendLeaderboard(period: LeaderboardPeriod) async throws -> [LeaderboardEntry] {
        try await client
            .rpc("get_friend_leaderboard", params: FriendLeaderboardRPCPayload(period: period))
            .execute()
            .value
    }

    func getGlobalLeaderboard(
        period: LeaderboardPeriod,
        limit: Int = 50
    ) async throws -> [LeaderboardEntry] {
        try await client
            .rpc(
                "get_global_leaderboard",
                params: GlobalLeaderboardRPCPayload(period: period, limit: limit)
            )
            .execute()
            .value
    }
}

nonisolated private struct FriendLeaderboardRPCPayload: Encodable {
    let period: LeaderboardPeriod

    enum CodingKeys: String, CodingKey {
        case period = "p_period"
    }
}

nonisolated private struct GlobalLeaderboardRPCPayload: Encodable {
    let period: LeaderboardPeriod
    let limit: Int

    enum CodingKeys: String, CodingKey {
        case period = "p_period"
        case limit = "p_limit"
    }
}
