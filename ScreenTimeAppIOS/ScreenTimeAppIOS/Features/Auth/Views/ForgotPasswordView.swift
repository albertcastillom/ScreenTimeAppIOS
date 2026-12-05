//
//  ForgotPasswordView.swift
//  ScreenTimeAppIOS
//

import SwiftUI

private enum Field: Hashable {
    case email
}

struct ForgotPasswordView: View {
    @Environment(AuthManager.self) private var authManager
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: Field?

    @State private var email = ""

    var body: some View {
        ZStack {
            AppTheme.authSurfaceColor.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    Spacer(minLength: 80)

                    Image(systemName: "envelope.badge")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(AppTheme.accentColor)
                        .accessibilityHidden(true)

                    Text("Reset Your Password")
                        .font(.title)
                        .fontWeight(.bold)
                        .foregroundStyle(AppTheme.authPrimaryTextColor)

                    Text("Enter the email address for your account and we'll send you a password-reset link.")
                        .font(.body)
                        .foregroundStyle(AppTheme.authPrimaryTextColor)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    TextField("Email Address", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .email)
                        .submitLabel(.send)
                        .authInputStyle()
                        .onSubmit(sendResetLink)

                    Button(action: sendResetLink) {
                        Group {
                            if authManager.isRequestingPasswordReset {
                                ProgressView()
                            } else {
                                Text("Send Reset Link")
                            }
                        }
                        .authPrimaryButtonStyle()
                    }
                    .disabled(authManager.isRequestingPasswordReset)

                    passwordResetFeedback

                    Button("Back to Login") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .foregroundStyle(AppTheme.authPrimaryTextColor)

                    Spacer(minLength: 40)
                }
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationBarBackButtonHidden(authManager.isRequestingPasswordReset)
        .onAppear {
            authManager.clearPasswordResetFeedback()
        }
        .onChange(of: email) { _, _ in
            authManager.clearPasswordResetFeedback()
        }
    }
}

private extension ForgotPasswordView {
    @ViewBuilder
    var passwordResetFeedback: some View {
        if let message = authManager.passwordResetError {
            Text(message)
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
                .accessibilityLabel("Password reset error: \(message)")
        } else if let message = authManager.passwordResetNotice {
            Label(message, systemImage: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(AppTheme.authPrimaryTextColor)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }

    func sendResetLink() {
        focusedField = nil
        Task {
            await authManager.requestPasswordReset(email: email)
        }
    }
}

#Preview {
    NavigationStack {
        ForgotPasswordView()
            .environment(AuthManager(service: SupabaseAuthService()))
    }
}
