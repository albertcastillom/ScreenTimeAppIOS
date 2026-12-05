import SwiftUI

struct FriendInviteConfirmationView: View {
    let inviterID: UUID
    let onFinish: () -> Void

    @Bindable var viewModel: FriendInviteViewModel

    var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.appBackgroundColor
                    .ignoresSafeArea()

                content
                    .padding(24)
            }
            .navigationTitle("Friend Invitation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") {
                        onFinish()
                    }
                    .disabled(viewModel.isSubmitting)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(viewModel.isSubmitting)
        .task(id: inviterID) {
            await viewModel.load(inviterID: inviterID)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            VStack(spacing: 14) {
                ProgressView()
                Text("Loading invitation…")
                    .foregroundStyle(AppTheme.secondaryTextColor)
            }

        case .failed:
            VStack(spacing: 18) {
                ContentUnavailableView(
                    "Invitation Unavailable",
                    systemImage: "person.crop.circle.badge.exclamationmark",
                    description: Text(
                        viewModel.loadErrorMessage
                            ?? "This friend invitation could not be loaded."
                    )
                )

                Button("Try Again") {
                    Task {
                        await viewModel.load(inviterID: inviterID)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.buttonBackgroundColor)
            }

        default:
            invitationDetails
        }
    }

    private var invitationDetails: some View {
        VStack(spacing: 20) {
            Image(systemName: statusSystemImage)
                .font(.system(size: 58, weight: .semibold))
                .foregroundStyle(AppTheme.accentColor)

            VStack(spacing: 8) {
                if let inviter = viewModel.inviter {
                    Text(inviter.username)
                        .font(.title2.bold())
                        .foregroundStyle(AppTheme.primaryTextColor)
                }

                Text(statusMessage)
                    .foregroundStyle(AppTheme.secondaryTextColor)
                    .multilineTextAlignment(.center)
            }

            if let errorMessage = viewModel.actionErrorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }

            Button {
                performPrimaryAction()
            } label: {
                HStack(spacing: 10) {
                    if viewModel.isSubmitting {
                        ProgressView()
                            .tint(AppTheme.buttonForegroundColor)
                    }

                    Text(primaryButtonTitle)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
            .background(AppTheme.buttonBackgroundColor)
            .foregroundStyle(AppTheme.buttonForegroundColor)
            .clipShape(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .disabled(viewModel.isSubmitting)
        }
    }

    private var statusMessage: String {
        let username = viewModel.inviter?.username ?? "This person"

        switch viewModel.state {
        case .available:
            return "\(username) invited you to connect on ScreenTime."
        case .incomingRequest:
            return "\(username) has already sent you a friend request."
        case .outgoingRequest:
            return "Your friend request to \(username) is already pending."
        case .alreadyFriends:
            return "You and \(username) are already friends."
        case .blocked:
            return "This invitation is not available."
        case .selfInvite:
            return "You cannot add yourself as a friend."
        case .completed:
            return "You are all set. You can now connect with \(username) in ScreenTime."
        case .loading, .failed:
            return ""
        }
    }

    private var statusSystemImage: String {
        switch viewModel.state {
        case .completed, .alreadyFriends:
            return "person.2.circle.fill"
        case .outgoingRequest, .incomingRequest:
            return "person.crop.circle.badge.clock"
        case .blocked, .selfInvite:
            return "person.crop.circle.badge.xmark"
        default:
            return "person.crop.circle.badge.plus"
        }
    }

    private var primaryButtonTitle: String {
        switch viewModel.state {
        case .available:
            return "Send Friend Request"
        case .incomingRequest:
            return "Accept Friend Request"
        case .completed, .outgoingRequest, .alreadyFriends, .blocked, .selfInvite:
            return "Done"
        case .loading, .failed:
            return "Continue"
        }
    }

    private func performPrimaryAction() {
        switch viewModel.state {
        case .available, .incomingRequest:
            Task {
                await viewModel.performPrimaryAction()
            }
        default:
            onFinish()
        }
    }
}
