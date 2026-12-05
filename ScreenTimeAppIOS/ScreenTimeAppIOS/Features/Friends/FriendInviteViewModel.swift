import Foundation
import Observation

enum FriendInviteState: Equatable {
    case loading
    case available
    case incomingRequest(Friendship)
    case outgoingRequest
    case alreadyFriends
    case blocked
    case selfInvite
    case completed
    case failed
}

@Observable
@MainActor
final class FriendInviteViewModel {
    private(set) var inviter: Profile?
    private(set) var state: FriendInviteState = .loading
    private(set) var isSubmitting = false
    private(set) var loadErrorMessage: String?
    private(set) var actionErrorMessage: String?

    private let friendshipService: any FriendshipServicing
    private let profileService: any ProfileServicing

    init() {
        let profileService = ProfileService()
        self.profileService = profileService
        self.friendshipService = FriendshipService(profileService: profileService)
    }

    init(
        friendshipService: any FriendshipServicing,
        profileService: any ProfileServicing
    ) {
        self.friendshipService = friendshipService
        self.profileService = profileService
    }

    func load(inviterID: UUID) async {
        state = .loading
        inviter = nil
        loadErrorMessage = nil
        actionErrorMessage = nil

        do {
            let currentProfile = try await profileService.getCurrentProfile()

            guard currentProfile.id != inviterID else {
                inviter = currentProfile
                state = .selfInvite
                return
            }

            async let inviterProfile = profileService.getProfile(id: inviterID)
            async let friendships = friendshipService.getFriendships(with: inviterID)

            let (loadedInviter, loadedFriendships) = try await (
                inviterProfile,
                friendships
            )

            inviter = loadedInviter
            state = relationshipState(
                from: loadedFriendships,
                currentUserID: currentProfile.id,
                inviterID: inviterID
            )
        } catch {
            loadErrorMessage = "This friend invitation could not be loaded."
            state = .failed
        }
    }

    func performPrimaryAction() async {
        guard !isSubmitting else {
            return
        }

        actionErrorMessage = nil

        switch state {
        case .available:
            guard let inviter else {
                return
            }

            isSubmitting = true
            defer { isSubmitting = false }

            do {
                _ = try await friendshipService.sendFriendRequest(to: inviter.id)
                state = .completed
            } catch {
                actionErrorMessage = "The friend request could not be sent. Please try again."
            }

        case .incomingRequest(let request):
            isSubmitting = true
            defer { isSubmitting = false }

            do {
                _ = try await friendshipService.acceptFriendRequest(id: request.id)
                state = .completed
            } catch {
                actionErrorMessage = "The friend request could not be accepted. Please try again."
            }

        default:
            return
        }
    }

    func reset() {
        inviter = nil
        state = .loading
        isSubmitting = false
        loadErrorMessage = nil
        actionErrorMessage = nil
    }

    private func relationshipState(
        from friendships: [Friendship],
        currentUserID: UUID,
        inviterID: UUID
    ) -> FriendInviteState {
        if friendships.contains(where: { $0.status == .blocked }) {
            return .blocked
        }

        if friendships.contains(where: { $0.status == .accepted }) {
            return .alreadyFriends
        }

        if let incomingRequest = friendships.first(where: { friendship in
            friendship.status == .pending
                && friendship.requesterID == inviterID
                && friendship.addresseeID == currentUserID
        }) {
            return .incomingRequest(incomingRequest)
        }

        if friendships.contains(where: { friendship in
            friendship.status == .pending
                && friendship.requesterID == currentUserID
                && friendship.addresseeID == inviterID
        }) {
            return .outgoingRequest
        }

        return .available
    }
}
