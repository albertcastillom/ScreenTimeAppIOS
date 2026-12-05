//
//  ProfileViewModel.swift
//  ScreenTimeAppIOS
//

import Foundation
import Observation

@Observable
@MainActor
final class ProfileViewModel {
    var profile: Profile?
    var friendsCount = 0
    var sessionsCount = 0
    var isLoading = false
    var isUpdatingLeaderboardVisibility = false
    var leaderboardUpdateError: String?
    var errorMessage: String?

    private let profileService: any ProfileServicing
    private let friendshipService: any FriendshipServicing
    private let focusSessionService: any FocusSessionServicing

    init() {
        let profileService = ProfileService()
        self.profileService = profileService
        self.friendshipService = FriendshipService(profileService: profileService)
        self.focusSessionService = FocusSessionService()
    }

    init(
        profileService: any ProfileServicing,
        friendshipService: any FriendshipServicing,
        focusSessionService: any FocusSessionServicing
    ) {
        self.profileService = profileService
        self.friendshipService = friendshipService
        self.focusSessionService = focusSessionService
    }

    func loadProfile() async {
        isLoading = true
        errorMessage = nil

        do {
            async let profile = profileService.getCurrentProfile()
            async let friends = friendshipService.getAcceptedFriendsCount()
            async let sessions = focusSessionService.getTotalUserFocusSessions()

            self.profile = try await profile
            self.friendsCount = try await friends
            self.sessionsCount = try await sessions
        } catch {
            errorMessage = "Failed to load profile."
            print("DEBUG: Failed to load profile: \(error)")
        }

        isLoading = false
    }
    
    func updateGlobalLeaderboardVisibility(_ isVisible: Bool) async {
        guard let profile else{
            return
        }
        
        let previousValue = profile.showOnGlobalLeaderboard
        //update screen first
        self.profile?.showOnGlobalLeaderboard = isVisible
        isUpdatingLeaderboardVisibility = true
        leaderboardUpdateError = nil
        
        defer {
            isUpdatingLeaderboardVisibility = false
        }
        do{
            try await profileService.updateGlobalLeaderboardVisibility(isVisible)
        }catch{
            //restore old value if supabase error
            self.profile?.showOnGlobalLeaderboard = previousValue
            leaderboardUpdateError = "Unable to Update leaderboard visibility."
            
            print("DEBUG: Failed to update leaderboard visibility: \(error)")
        }
    }

    func updateUsername(_ username: String) async {
        do {
            profile = try await profileService.updateCurrentUsername(username)
        } catch {
            errorMessage = "Failed to update username."
            print("DEBUG: Failed to update username: \(error)")
        }
    }
}
