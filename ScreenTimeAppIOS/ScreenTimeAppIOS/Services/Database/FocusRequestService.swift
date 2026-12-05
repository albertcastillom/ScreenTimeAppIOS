import Foundation
import Supabase

protocol FocusRequestServicing {
    func getIncomingFocusRequests() async throws -> [FocusRequest]
    func getOutgoingFocusRequests() async throws -> [FocusRequest]
    func getAcceptedOutgoingFocusRequests() async throws -> [FocusRequest]
    func createFocusRequest(approverID: UUID, durationMinutes: Int, goal: String?) async throws -> FocusRequest
    func acceptFocusRequest(id: UUID) async throws -> FocusRequest
    func declineFocusRequest(id: UUID) async throws -> FocusRequest
    func activateFocusRequest(id: UUID) async throws -> FocusRequest
    func cancelFocusRequest(id: UUID) async throws -> FocusRequest
    func acceptedFocusRequestUpdates() async throws -> AsyncThrowingStream<FocusRequest, Error>
}

struct FocusRequestService: FocusRequestServicing {
    private let client: SupabaseClient
    private let session: SupabaseSession

    init(client: SupabaseClient = SupabaseClientProvider.shared) {
        self.client = client
        self.session = SupabaseSession(client: client)
    }

    func getIncomingFocusRequests() async throws -> [FocusRequest] {
        let userID = try await session.currentUserID()
        let requests: [FocusRequest] = try await client
            .from("focus_requests")
            .select()
            .eq("approver_id", value: userID.uuidString)
            .execute()
            .value
        return try await attachingVisibleGoals(to: requests)
    }

    func getOutgoingFocusRequests() async throws -> [FocusRequest] {
        let userID = try await session.currentUserID()
        let requests: [FocusRequest] = try await client
            .from("focus_requests")
            .select()
            .eq("requester_id", value: userID.uuidString)
            .execute()
            .value
        return try await attachingVisibleGoals(to: requests)
    }

    func getAcceptedOutgoingFocusRequests() async throws -> [FocusRequest] {
        let userID = try await session.currentUserID()
        return try await client
            .from("focus_requests")
            .select()
            .eq("requester_id", value: userID.uuidString)
            .eq("status", value: FocusRequestStatus.accepted.rawValue)
            .execute()
            .value
    }

    func createFocusRequest(
        approverID: UUID,
        durationMinutes: Int,
        goal: String?
    ) async throws -> FocusRequest {
        let normalizedGoal = normalizedGoal(goal)
        let payload = CreateFocusRequestRPCPayload(
            approverID: approverID,
            durationMinutes: durationMinutes,
            goal: normalizedGoal
        )
        var request: FocusRequest = try await client
            .rpc("create_focus_request", params: payload)
            .single()
            .execute()
            .value
        request.goal = normalizedGoal
        return request
    }

    func acceptFocusRequest(id: UUID) async throws -> FocusRequest {
        try await performRequestRPC("accept_focus_request", id: id)
    }

    func declineFocusRequest(id: UUID) async throws -> FocusRequest {
        try await performRequestRPC("decline_focus_request", id: id)
    }

    func activateFocusRequest(id: UUID) async throws -> FocusRequest {
        try await performRequestRPC("mark_focus_request_activated", id: id)
    }

    func cancelFocusRequest(id: UUID) async throws -> FocusRequest {
        try await performRequestRPC("cancel_focus_request", id: id)
    }

    func acceptedFocusRequestUpdates() async throws -> AsyncThrowingStream<FocusRequest, Error> {
        let requesterID = try await session.currentUserID()
        let topic = "focus_requests:\(requesterID.uuidString.lowercased())"
        let channel = client.realtimeV2.channel(topic) {
            $0.isPrivate = true
        }
        let updates = channel.broadcastStream(event: "UPDATE")
        try await channel.subscribeWithError()

        return AsyncThrowingStream { continuation in
            let task = Task {
                for await message in updates {
                    guard let request = decodeAcceptedFocusRequest(from: message) else {
                        continue
                    }
                    continuation.yield(request)
                }
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
                Task {
                    await channel.unsubscribe()
                }
            }
        }
    }

    private func performRequestRPC(_ name: String, id: UUID) async throws -> FocusRequest {
        try await client
            .rpc(name, params: FocusRequestRPCPayload(requestID: id))
            .single()
            .execute()
            .value
    }

    private func attachingVisibleGoals(to requests: [FocusRequest]) async throws -> [FocusRequest] {
        guard !requests.isEmpty else {
            return requests
        }

        let requestIDs = requests.map { $0.id.uuidString }
        let goalRecords: [FocusRequestGoalRecord] = try await client
            .from("focus_request_goals")
            .select()
            .in("focus_request_id", values: requestIDs)
            .execute()
            .value
        let goalsByRequestID = Dictionary(
            uniqueKeysWithValues: goalRecords.map { ($0.focusRequestID, $0.goal) }
        )
        return requests.map { request in
            var request = request
            request.goal = goalsByRequestID[request.id]
            return request
        }
    }

    private func normalizedGoal(_ goal: String?) -> String? {
        goal?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private func decodeAcceptedFocusRequest(from message: JSONObject) -> FocusRequest? {
        guard let payload = message["payload"],
              let data = try? JSONEncoder().encode(payload),
              let change = try? JSONDecoder().decode(FocusRequestBroadcastPayload.self, from: data),
              change.record.status == .accepted else {
            return nil
        }
        return change.record.focusRequest
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

nonisolated private struct CreateFocusRequestRPCPayload: Encodable {
    let approverID: UUID
    let durationMinutes: Int
    let goal: String?

    enum CodingKeys: String, CodingKey {
        case approverID = "p_approver_id"
        case durationMinutes = "p_duration_minutes"
        case goal = "p_goal"
    }
}

nonisolated private struct FocusRequestRPCPayload: Encodable {
    let requestID: UUID

    enum CodingKeys: String, CodingKey {
        case requestID = "request_id"
    }
}

nonisolated private struct FocusRequestGoalRecord: Decodable {
    let focusRequestID: UUID
    let goal: String

    enum CodingKeys: String, CodingKey {
        case focusRequestID = "focus_request_id"
        case goal
    }
}

nonisolated private struct FocusRequestRealtimeRecord: Decodable {
    let id: UUID
    let requesterID: UUID
    let approverID: UUID
    let durationMinutes: Int
    let status: FocusRequestStatus

    enum CodingKeys: String, CodingKey {
        case id
        case requesterID = "requester_id"
        case approverID = "approver_id"
        case durationMinutes = "duration_minutes"
        case status
    }

    var focusRequest: FocusRequest {
        FocusRequest(
            id: id,
            requesterID: requesterID,
            approverID: approverID,
            durationMinutes: durationMinutes,
            goal: nil,
            status: status,
            createdAt: nil,
            respondedAt: nil,
            activatedAt: nil,
            endsAt: nil
        )
    }
}

nonisolated private struct FocusRequestBroadcastPayload: Decodable {
    let record: FocusRequestRealtimeRecord
}
