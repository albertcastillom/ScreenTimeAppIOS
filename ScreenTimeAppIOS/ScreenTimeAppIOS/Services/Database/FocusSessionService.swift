import Foundation
import Supabase

protocol FocusSessionServicing {
    func getTotalUserFocusSessions() async throws -> Int
    func getTotalUserFocusDuration() async throws -> Int
    func startLocalFocusSession(durationMinutes: Int, goal: String?) async throws -> FocusSession
    func endFocusSessionEarly(id: UUID) async throws -> FocusSession
    func reconcileElapsedFocusSession(id: UUID) async throws -> FocusSession
    func reconcileElapsedFocusSessions() async throws -> Int
}

struct FocusSessionService: FocusSessionServicing {
    private let client: SupabaseClient
    private let session: SupabaseSession

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
        self.session = SupabaseSession(client: client)
    }

    func getTotalUserFocusSessions() async throws -> Int {
        let userID = try await session.currentUserID()
        let response = try await client
            .from("focus_sessions")
            .select(head: true, count: .exact)
            .eq("user_id", value: userID.uuidString)
            .in("status", values: [
                FocusSessionStatus.completed.rawValue,
                FocusSessionStatus.completedEarly.rawValue
            ])
            .execute()
        return response.count ?? 0
    }

    func getTotalUserFocusDuration() async throws -> Int {
        let userID = try await session.currentUserID()
        return try await client
            .rpc("get_user_total_focus_duration", params: ["target_user_id": userID.uuidString])
            .execute()
            .value
    }

    func startLocalFocusSession(durationMinutes: Int, goal: String?) async throws -> FocusSession {
        try await client
            .rpc(
                "start_local_focus_session",
                params: StartLocalFocusSessionRPCPayload(
                    durationMinutes: durationMinutes,
                    goal: normalizedGoal(goal)
                )
            )
            .single()
            .execute()
            .value
    }

    func endFocusSessionEarly(id: UUID) async throws -> FocusSession {
        try await performSessionRPC("end_focus_session_early", id: id)
    }

    func reconcileElapsedFocusSession(id: UUID) async throws -> FocusSession {
        try await performSessionRPC("reconcile_elapsed_focus_session", id: id)
    }

    func reconcileElapsedFocusSessions() async throws -> Int {
        try await client.rpc("reconcile_elapsed_focus_sessions").execute().value
    }

    private func performSessionRPC(_ name: String, id: UUID) async throws -> FocusSession {
        try await client
            .rpc(name, params: FocusSessionRPCPayload(sessionID: id))
            .single()
            .execute()
            .value
    }

    private func normalizedGoal(_ goal: String?) -> String? {
        guard let goal else { return nil }
        let trimmedGoal = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedGoal.isEmpty ? nil : trimmedGoal
    }
}

nonisolated private struct StartLocalFocusSessionRPCPayload: Encodable {
    let durationMinutes: Int
    let goal: String?

    enum CodingKeys: String, CodingKey {
        case durationMinutes = "duration_minutes"
        case goal
    }
}

nonisolated private struct FocusSessionRPCPayload: Encodable {
    let sessionID: UUID

    enum CodingKeys: String, CodingKey {
        case sessionID = "session_id"
    }
}
