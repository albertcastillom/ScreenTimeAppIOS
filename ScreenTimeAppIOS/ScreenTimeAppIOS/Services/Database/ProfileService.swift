import Foundation
import Supabase

protocol ProfileServicing {
    func getCurrentProfile() async throws -> Profile
    func getProfile(id: UUID) async throws -> Profile
    func searchProfiles(usernameQuery: String) async throws -> [Profile]
    func updateCurrentUsername(_ username: String) async throws -> Profile
    func updateGlobalLeaderboardVisibility(_ isVisible: Bool) async throws
    func deleteProfile(id: UUID) async throws
}

struct ProfileService: ProfileServicing {
    private let client: SupabaseClient
    private let session: SupabaseSession

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
        self.session = SupabaseSession(client: client)
    }

    func getCurrentProfile() async throws -> Profile {
        try await getProfile(id: session.currentUserID())
    }

    func getProfile(id: UUID) async throws -> Profile {
        try await client
            .from("profiles")
            .select()
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    func searchProfiles(usernameQuery: String) async throws -> [Profile] {
        try await client
            .from("profiles")
            .select()
            .ilike("username", pattern: "%\(usernameQuery)%")
            .execute()
            .value
    }

    func updateCurrentUsername(_ username: String) async throws -> Profile {
        let userID = try await session.currentUserID()
        let payload = ProfileUpdatePayload(username: username)

        return try await client
            .from("profiles")
            .update(payload)
            .eq("id", value: userID.uuidString)
            .select()
            .single()
            .execute()
            .value
    }

    func updateGlobalLeaderboardVisibility(_ isVisible: Bool) async throws {
        let userID = try await session.currentUserID()

        try await client
            .from("profiles")
            .update(["show_on_global_leaderboard": isVisible])
            .eq("id", value: userID.uuidString)
            .execute()
    }

    func deleteProfile(id: UUID) async throws {
        try await client
            .from("profiles")
            .delete()
            .eq("id", value: id.uuidString)
            .execute()
    }
}

nonisolated private struct ProfileUpdatePayload: Encodable {
    let username: String?
}
