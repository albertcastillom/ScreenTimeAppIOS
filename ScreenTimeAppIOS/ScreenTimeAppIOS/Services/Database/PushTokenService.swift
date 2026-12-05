import Foundation
import Supabase

protocol PushTokenServicing {
    func registerPushToken(_ deviceToken: String, environment: String, bundleID: String) async throws
    func deletePushToken(_ deviceToken: String) async throws
}

struct PushTokenService: PushTokenServicing {
    private let client: SupabaseClient
    private let session: SupabaseSession

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
        self.session = SupabaseSession(client: client)
    }

    func registerPushToken(
        _ deviceToken: String,
        environment: String,
        bundleID: String
    ) async throws {
        let payload = PushTokenUpsertPayload(
            deviceToken: deviceToken,
            userID: try await session.currentUserID(),
            environment: environment,
            bundleID: bundleID,
            updatedAt: Date()
        )
        try await client.from("push_tokens").upsert(payload, onConflict: "device_token").execute()
    }

    func deletePushToken(_ deviceToken: String) async throws {
        let userID = try await session.currentUserID()
        try await client
            .from("push_tokens")
            .delete()
            .eq("device_token", value: deviceToken)
            .eq("user_id", value: userID.uuidString)
            .execute()
    }
}

nonisolated private struct PushTokenUpsertPayload: Encodable {
    let deviceToken: String
    let userID: UUID
    let platform = "ios"
    let environment: String
    let bundleID: String
    let updatedAt: Date

    enum CodingKeys: String, CodingKey {
        case deviceToken = "device_token"
        case userID = "user_id"
        case platform
        case environment
        case bundleID = "bundle_id"
        case updatedAt = "updated_at"
    }
}
