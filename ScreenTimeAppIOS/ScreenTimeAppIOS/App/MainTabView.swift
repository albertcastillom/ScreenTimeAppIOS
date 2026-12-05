//
//  MainTabView.swift
//  ScreenTimeAppIOS
//
//  Created by Albert Castillo on 7/25/26.
//

import SwiftUI

struct MainTabView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var focusRequestCoordinator = FocusRequestCoordinator()

    var body: some View {
        TabView {
            Tab(AppTheme.homeString, systemImage: AppTheme.homeIconString) {
                NavigationStack {
                    HomeView()
                }
            }
            Tab(AppTheme.friendsString, systemImage: AppTheme.friendsIconString) {
                NavigationStack {
                    FriendsView()
                }
            }
            Tab(AppTheme.leaderboardString, systemImage: AppTheme.leaderboardIconString) {
                NavigationStack {
                    LeaderboardView()
                }
            }
        }
        .tint(AppTheme.accentColor)
        .toolbarBackground(.visible, for: .tabBar)
        .toolbarBackground(.ultraThinMaterial, for: .tabBar)
        .task {
            // One coordinator owns both the Realtime listener and the blocking
            // model shared by every tab through the environment.
            await focusRequestCoordinator.appBlockingModel.reconcileElapsedFocusSession()
            focusRequestCoordinator.start()
            await focusRequestCoordinator.reconcileAcceptedRequests()
        }
        .environment(focusRequestCoordinator.appBlockingModel)
        .onChange(of: scenePhase) { _, newPhase in
            guard newPhase == .active else {
                return
            }

            // Reconcile immediately after foregrounding; Realtime sockets can be
            // suspended while the app is in the background.
            focusRequestCoordinator.appBlockingModel.refreshBlockingState()
            Task {
                await focusRequestCoordinator.appBlockingModel.reconcileElapsedFocusSession()
                focusRequestCoordinator.start()
                await focusRequestCoordinator.reconcileAcceptedRequests()
            }
        }
        .onDisappear {
            focusRequestCoordinator.stop()
        }
    }
}

#Preview {
    MainTabView()
        .environment(AuthManager(service: SupabaseAuthService()))
}
