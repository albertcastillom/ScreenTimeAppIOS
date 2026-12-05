import Foundation
import Supabase

protocol FriendshipServicing {
    func getFriends() async throws -> [Profile]
    func getAcceptedFriendsCount() async throws -> Int
    func getAcceptedFriendships(for userID: UUID?) async throws -> [Friendship]
    func getFriendships(with userID: UUID) async throws -> [Friendship]
    func getPendingFriendRequests() async throws -> [Friendship]
    func getOutgoingPendingFriendRequests() async throws -> [Friendship]
    func sendFriendRequest(to addresseeID: UUID) async throws -> Friendship
    func acceptFriendRequest(id: UUID) async throws -> Friendship
    func rejectFriendRequest(id: UUID) async throws -> Friendship
    func deleteFriendship(id: UUID) async throws
}

struct FriendshipService: FriendshipServicing {
    private let client: SupabaseClient
    private let session: SupabaseSession
    private let profileService: any ProfileServicing

    init(
        client: SupabaseClient = SupabaseClientProvider.shared,
        profileService: (any ProfileServicing)? = nil
    ) {
        self.client = client
        self.session = SupabaseSession(client: client)
        self.profileService = profileService ?? ProfileService(client: client)
    }

    func getFriends() async throws -> [Profile] {
        let currentUserID = try await session.currentUserID()
        let friendships = try await getAcceptedFriendships(for: currentUserID)
        let friendIDs = friendships.map { friendship in
            friendship.requesterID == currentUserID ? friendship.addresseeID : friendship.requesterID
        }

        var friends: [Profile] = []
        for friendID in friendIDs {
            friends.append(try await profileService.getProfile(id: friendID))
        }
        return friends
    }

    func getAcceptedFriendsCount() async throws -> Int {
        let userID = try await session.currentUserID()
        let response = try await client
            .from("friendships")
            .select("*", head: true, count: .exact)
            .or("requester_id.eq.\(userID.uuidString),addressee_id.eq.\(userID.uuidString)")
            .eq("status", value: FriendshipStatus.accepted.rawValue)
            .execute()
        return response.count ?? 0
    }

    func getAcceptedFriendships(for userID: UUID? = nil) async throws -> [Friendship] {
        let userID = try await session.resolvedUserID(userID)
        return try await client
            .from("friendships")
            .select()
            .or("requester_id.eq.\(userID.uuidString),addressee_id.eq.\(userID.uuidString)")
            .eq("status", value: FriendshipStatus.accepted.rawValue)
            .execute()
            .value
    }

    func getFriendships(with userID: UUID) async throws -> [Friendship] {
        let currentUserID = try await session.currentUserID()
        let friendships: [Friendship] = try await client
            .from("friendships")
            .select()
            .or(
                "requester_id.eq.\(currentUserID.uuidString),addressee_id.eq.\(currentUserID.uuidString)"
            )
            .execute()
            .value

        return friendships.filter { friendship in
            (friendship.requesterID == currentUserID && friendship.addresseeID == userID)
                || (friendship.requesterID == userID && friendship.addresseeID == currentUserID)
        }
    }

    func getPendingFriendRequests() async throws -> [Friendship] {
        let userID = try await session.currentUserID()
        return try await client
            .from("friendships")
            .select()
            .eq("addressee_id", value: userID.uuidString)
            .eq("status", value: FriendshipStatus.pending.rawValue)
            .execute()
            .value
    }

    func getOutgoingPendingFriendRequests() async throws -> [Friendship] {
        let userID = try await session.currentUserID()
        return try await client
            .from("friendships")
            .select()
            .eq("requester_id", value: userID.uuidString)
            .eq("status", value: FriendshipStatus.pending.rawValue)
            .execute()
            .value
    }

    func sendFriendRequest(to addresseeID: UUID) async throws -> Friendship {
        let payload = FriendshipInsertPayload(
            requesterID: try await session.currentUserID(),
            addresseeID: addresseeID,
            status: .pending
        )
        return try await client
            .from("friendships")
            .insert(payload)
            .select()
            .single()
            .execute()
            .value
    }

    func acceptFriendRequest(id: UUID) async throws -> Friendship {
        try await updateFriendshipStatus(id: id, status: .accepted)
    }

    func rejectFriendRequest(id: UUID) async throws -> Friendship {
        try await updateFriendshipStatus(id: id, status: .declined)
    }

    func deleteFriendship(id: UUID) async throws {
        try await client.from("friendships").delete().eq("id", value: id.uuidString).execute()
    }

    private func updateFriendshipStatus(id: UUID, status: FriendshipStatus) async throws -> Friendship {
        try await client
            .from("friendships")
            .update(FriendshipStatusUpdatePayload(status: status))
            .eq("id", value: id.uuidString)
            .select()
            .single()
            .execute()
            .value
    }
}

nonisolated private struct FriendshipInsertPayload: Encodable {
    let requesterID: UUID
    let addresseeID: UUID
    let status: FriendshipStatus

    enum CodingKeys: String, CodingKey {
        case requesterID = "requester_id"
        case addresseeID = "addressee_id"
        case status
    }
}

nonisolated private struct FriendshipStatusUpdatePayload: Encodable {
    let status: FriendshipStatus
}
