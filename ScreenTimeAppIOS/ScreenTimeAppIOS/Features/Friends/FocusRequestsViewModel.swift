//
//  FocusRequestsViewModel.swift
//  ScreenTimeAppIOS
//
//  Created by Albert Castillo on 8/10/26.
//

import Foundation
import Observation

@Observable
@MainActor
final class FocusRequestsViewModel {
    // MARK: - View State

    var friends: [Profile] = []
    var pendingFocusSessions: [FocusRequest] = []
    var sentFocusSessions: [FocusRequest] = []

    var pendingRequestProfilesByID: [UUID: Profile] = [:]
    var sentRequestProfilesByID: [UUID: Profile] = [:]

    var isLoading = false
    var errorMessage: String?

    // MARK: - Dependencies

    private let friendshipService: any FriendshipServicing
    private let focusRequestService: any FocusRequestServicing
    private let profileService: any ProfileServicing

    // MARK: - Initialization

    init() {
        let profileService = ProfileService()
        self.profileService = profileService
        self.friendshipService = FriendshipService(profileService: profileService)
        self.focusRequestService = FocusRequestService()
    }

    init(
        friendshipService: any FriendshipServicing,
        focusRequestService: any FocusRequestServicing,
        profileService: any ProfileServicing
    ) {
        self.friendshipService = friendshipService
        self.focusRequestService = focusRequestService
        self.profileService = profileService
    }

    // MARK: - Derived State

    var hasPendingFocusSessions: Bool {
        !pendingFocusSessions.isEmpty
    }

    var hasSentFocusSessions: Bool {
        !sentFocusSessions.isEmpty
    }

    // MARK: - Screen Loading

    func loadFocusSessionScreen() async {
        isLoading = true
        errorMessage = nil

        do {
            async let friends = friendshipService.getFriends()
            async let incomingFocusSessions = focusRequestService.getIncomingFocusRequests()
            async let outgoingFocusSessions = focusRequestService.getOutgoingFocusRequests()

            self.friends = try await friends
            self.pendingFocusSessions = try await incomingFocusSessions.filter { $0.status == .pending }
            self.sentFocusSessions = try await outgoingFocusSessions.filter { $0.status == .pending }
            self.pendingRequestProfilesByID = try await loadProfilesByID(
                self.pendingFocusSessions.map(\.requesterID)
            )
            self.sentRequestProfilesByID = try await loadProfilesByID(
                self.sentFocusSessions.map(\.approverID)
            )
        } catch {
            errorMessage = "Failed to load focus sessions."
        }

        isLoading = false
    }

    // MARK: - Display Helpers

    func usernameForPendingFocusSessionRequest(_ request: FocusRequest) -> String {
        pendingRequestProfilesByID[request.requesterID]?.username ?? "Unknown user"
    }

    func usernameForSentFocusSessionRequest(_ request: FocusRequest) -> String {
        sentRequestProfilesByID[request.approverID]?.username ?? "Unknown user"
    }

    // MARK: - Send Requests

    func sendFocusSessionRequest(
        to friend: Profile?,
        durationMinutes: Int?,
        goal: String?
    ) async {
        guard let friend else {
            errorMessage = "Choose a friend first."
            return
        }

        guard let durationMinutes else {
            errorMessage = "Choose a duration first."
            return
        }

        await createFocusSessionRequest(
            approverID: friend.id,
            approverProfile: friend,
            durationMinutes: durationMinutes,
            goal: goal
        )
    }

    private func createFocusSessionRequest(
        approverID: UUID,
        approverProfile: Profile,
        durationMinutes: Int,
        goal: String?
    ) async {
        errorMessage = nil

        do {
            let request = try await focusRequestService.createFocusRequest(
                approverID: approverID,
                durationMinutes: durationMinutes,
                goal: goal
            )
            sentFocusSessions.append(request)
            sentRequestProfilesByID[approverID] = approverProfile
        } catch {
            errorMessage = "Failed to send focus request."
        }
    }

    // MARK: - Incoming Request Actions

    func acceptFocusSessionRequest(_ request: FocusRequest) async {
        errorMessage = nil

        do {
            _ = try await focusRequestService.acceptFocusRequest(id: request.id)
            pendingFocusSessions.removeAll { $0.id == request.id }
            removePendingProfileIfUnused(for: request.requesterID)
        } catch {
            errorMessage = "Failed to accept focus request."
        }
    }

    func rejectFocusSessionRequest(_ request: FocusRequest) async {
        errorMessage = nil

        do {
            _ = try await focusRequestService.declineFocusRequest(id: request.id)
            pendingFocusSessions.removeAll { $0.id == request.id }
            removePendingProfileIfUnused(for: request.requesterID)
        } catch {
            errorMessage = "Failed to reject focus request."
        }
    }

    // MARK: - Outgoing Request Actions

    func cancelFocusSessionRequest(_ request: FocusRequest) async {
        errorMessage = nil

        do {
            _ = try await focusRequestService.cancelFocusRequest(id: request.id)
            sentFocusSessions.removeAll { $0.id == request.id }
            removeSentProfileIfUnused(for: request.approverID)
        } catch {
            errorMessage = "Failed to cancel focus request."
        }
    }

    // MARK: - Private Helpers

    private func loadProfilesByID(_ ids: [UUID]) async throws -> [UUID: Profile] {
        var profilesByID: [UUID: Profile] = [:]

        for id in Set(ids) {
            profilesByID[id] = try await profileService.getProfile(id: id)
        }

        return profilesByID
    }

    private func removePendingProfileIfUnused(for requesterID: UUID) {
        if !pendingFocusSessions.contains(where: { $0.requesterID == requesterID }) {
            pendingRequestProfilesByID.removeValue(forKey: requesterID)
        }
    }

    private func removeSentProfileIfUnused(for approverID: UUID) {
        if !sentFocusSessions.contains(where: { $0.approverID == approverID }) {
            sentRequestProfilesByID.removeValue(forKey: approverID)
        }
    }
}
