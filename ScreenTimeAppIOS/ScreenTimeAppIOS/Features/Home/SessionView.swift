//
//  SessionView.swift
//  ScreenTimeAppIOS
//
//  Created by Albert Castillo on 7/16/26.
//

import SwiftUI
import FamilyControls

struct SessionView: View {
    //grid util
    private let columns = [
        GridItem(.flexible()),
        GridItem(.flexible()),
        GridItem(.flexible())
    ]
    private let durations = [15, 25, 30, 45, 60, 90]
    private let maximumGoalLength = 500
    
    //state vars
    @Environment(AppBlockingModel.self) private var appBlockingModel
    @State private var focusSessionViewModel = FocusRequestsViewModel()
    @State private var selectedFriend: Profile?
    @State private var selectedDurationMinutes: Int?
    @State private var focusGoal = ""
    @State private var isUpdatingLocalSession = false
    @FocusState private var isGoalFieldFocused: Bool
    
    var body: some View {
        @Bindable var appBlockingModel = appBlockingModel

        ZStack {
            AppTheme.appBackgroundColor.ignoresSafeArea(edges: .all)
            
            if appBlockingModel.isBlocking {
                VStack {
                    activeSessionCard
                    Spacer()
                }
                
            }else {
                
                ScrollView {
                    VStack {
                        //Page Title
                        HStack {
                            Text("Start Focus Session")
                                .font(.title)
                                .bold()
                                .foregroundStyle(AppTheme.primaryTextColor)
                                .padding()
                            
                            Spacer()
                        }
                        
                        //Duration Selections
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Duration")
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundStyle(AppTheme.textOnYellowColor)
                            
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach(durations, id: \.self) { minutes in
                                    durationButton(minutes: minutes)
                                }
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.cardBackgroundColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
                        .padding(.horizontal)

                        goalCard
                        
                        //friends to notify card
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Choose a friend to notify")
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundStyle(AppTheme.textOnYellowColor)
                            
                            Text("They'll get a request to start a session with you")
                                .foregroundStyle(AppTheme.textOnYellowColor)
                                .fontWeight(.semibold)
                            
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(focusSessionViewModel.friends) { friend in
                                    friendSelectionRow(friend)
                                }
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppTheme.cardBackgroundColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
                        .padding(.horizontal)
                        
                        if focusSessionViewModel.hasSentFocusSessions {
                            sentFocusRequestsCard
                        }
                        
                        //error messages with focus request
                        if let errorMessage = focusSessionViewModel.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal)
                        }
                        
                        //local block apps button(move later)
                     
                            Button {
                                isGoalFieldFocused = false
                                Task {
                                    await toggleLocalFocusSession()
                                }
                            } label: {
                                Text("Start Local Block")
                                    .frame(width: 360, height: 48)
                                    .font(.headline)
                                    .background(AppTheme.buttonBackgroundColor)
                                    .foregroundStyle(AppTheme.buttonForegroundColor)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .disabled(isUpdatingLocalSession)
                        
                        if let errorMessage = appBlockingModel.errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal)
                        }
                        
                        //send request to a friend
                        Button {
                            isGoalFieldFocused = false
                            Task {
                                
                                guard !appBlockingModel.isBlocking else {
                                    focusSessionViewModel.errorMessage = "Wait for current focus session to end"
                                    return
                                }
                                await focusSessionViewModel.sendFocusSessionRequest(
                                    to: selectedFriend,
                                    durationMinutes: selectedDurationMinutes,
                                    goal: focusGoal
                                )
                            }
                        } label: {
                            Text("Send Request")
                                .frame(width: 360, height: 48)
                                .font(.headline)
                                .background(AppTheme.buttonBackgroundColor)
                                .foregroundStyle(AppTheme.buttonForegroundColor)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        
                        Spacer()
                    }
                }
                .task {
                    await focusSessionViewModel.loadFocusSessionScreen()
                }
            }
            
        }
    }

    private var sentFocusRequestsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pending Approval")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(AppTheme.textOnYellowColor)

            ForEach(focusSessionViewModel.sentFocusSessions) { request in
                sentFocusRequestRow(request)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding(.horizontal)
    }

    private func sentFocusRequestRow(_ request: FocusRequest) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.badge.questionmark")
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: 30)
                .foregroundStyle(AppTheme.textOnYellowColor)

            VStack(alignment: .leading, spacing: 4) {
                Text(focusSessionViewModel.usernameForSentFocusSessionRequest(request))
                    .font(.headline)
                    .foregroundStyle(AppTheme.textOnYellowColor)

                Text("\(request.durationMinutes) min • \(request.status.rawValue.capitalized)")
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textOnYellowColor)

                if let goal = request.goal {
                    Text(goal)
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textOnYellowColor)
                        .lineLimit(3)
                }
            }

            Spacer()

            Button {
                Task {
                    await focusSessionViewModel.cancelFocusSessionRequest(request)
                }
            } label: {
                Text("Cancel")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(AppTheme.cardButtonBackgroundColor)
                    .foregroundStyle(AppTheme.cardButtonForegroundColor)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private func durationButton(minutes: Int) -> some View {
        let isSelected = selectedDurationMinutes == minutes
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        
        return Button {
            selectedDurationMinutes = minutes
        } label: {
            Text("\(minutes) min")
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(isSelected ? AppTheme.textOnYellowColor : AppTheme.cardButtonForegroundColor)
                .background(isSelected ? AppTheme.cardBackgroundColor : AppTheme.cardButtonBackgroundColor, in: shape)
                .overlay{
                    shape.strokeBorder(isSelected ? AppTheme.borderColor : .clear, lineWidth: 2)
                }
                .contentShape(shape)
        }
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Goal or note")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(AppTheme.textOnYellowColor)

            Text("Optional. Your friend can see this while deciding whether to accept.")
                .font(.subheadline)
                .foregroundStyle(AppTheme.textOnYellowColor)

            TextField(
                "What do you want to accomplish?",
                text: $focusGoal,
                axis: .vertical
            )
            .lineLimit(3...6)
            .focused($isGoalFieldFocused)
            .padding(12)
            .background(AppTheme.inputBackgroundColor)
            .foregroundStyle(AppTheme.primaryTextColor)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isGoalFieldFocused = false
                    }
                }
            }
            .onChange(of: focusGoal) { _, newValue in
                if newValue.count > maximumGoalLength {
                    focusGoal = String(newValue.prefix(maximumGoalLength))
                }
            }

            Text("\(focusGoal.count)/\(maximumGoalLength)")
                .font(.caption)
                .foregroundStyle(AppTheme.textOnYellowColor)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding(.horizontal)
    }

    private func friendSelectionRow(_ friend: Profile) -> some View {
        let isFriendSelected = selectedFriend?.id == friend.id

        return Button {
            selectedFriend = friend
        } label: {
            HStack {
                Image(systemName: isFriendSelected ? "checkmark.circle.fill" : "person.crop.circle")
                    .resizable()
                    .frame(width: 30, height: 30)
                    .foregroundStyle(AppTheme.textOnYellowColor)

                Text(friend.username)
                    .foregroundStyle(AppTheme.textOnYellowColor)

                Spacer()
            }
        }
        .buttonStyle(.plain)
    }

    private func toggleLocalFocusSession() async {
        guard !isUpdatingLocalSession else {
            return
        }

        isUpdatingLocalSession = true
        defer { isUpdatingLocalSession = false }

        if appBlockingModel.isBlocking {
            await appBlockingModel.endFocusSessionEarly()
        } else if let selectedDurationMinutes {
            await appBlockingModel.startLocalFocusSession(
                durationMinutes: selectedDurationMinutes,
                goal: focusGoal
            )
        } else {
            focusSessionViewModel.errorMessage = "Choose a duration first."
        }
    }
    
    private var activeSessionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Focus Session Active")
                .font(.title2.bold())
                .foregroundStyle(AppTheme.textOnYellowColor)

            if let endDate = appBlockingModel.sessionEndDate {
                let timerStartDate = Date()

                Text(
                    timerInterval: timerStartDate...max(endDate, timerStartDate),
                    countsDown: true
                )
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(AppTheme.textOnYellowColor)
            }

            if appBlockingModel.activeSessionSource == .local {
                Button {
                    Task {
                        await toggleLocalFocusSession()
                    }
                } label: {
                    Text("Stop")
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .font(.headline)
                        .background(AppTheme.cardButtonBackgroundColor)
                        .foregroundStyle(AppTheme.cardButtonForegroundColor)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(isUpdatingLocalSession)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackgroundColor)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding(.horizontal)
    }
}

#Preview {
    SessionView()
        .environment(AppBlockingModel())
        .environment(AuthManager(service: SupabaseAuthService()))
}
