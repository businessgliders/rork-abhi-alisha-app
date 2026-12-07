import AuthenticationServices
import SwiftUI

// MARK: - Header button

/// Top-right of the My Experience header: the way into Settings now that it has left
/// the iPhone's tab bar. A gear for guests; the person's initials once signed in.
struct ExperienceSettingsButton: View {
    let isGuest: Bool
    let action: () -> Void

    @State private var session = ChatSession.shared

    var body: some View {
        Button {
            BrandHaptics.tick()
            action()
        } label: {
            Group {
                if isGuest {
                    Image(systemName: "gearshape")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(BrandPalette.goldDeep)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(BrandPalette.card))
                        .overlay(Circle().stroke(BrandPalette.hairline, lineWidth: 1))
                } else {
                    ChatAvatar(initials: SettingsInfo.initials(session), size: 40, showsCrest: session.isFamilyMember)
                }
            }
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(Text("Settings"))
        .transition(.opacity)
    }
}

/// In Settings, for guests only: one quiet line that opens the Sign in with Apple
/// sheet on a tap. Never shown on its own; family are told to sign in anyway.
struct SettingsSignInLine: View {
    let action: () -> Void

    var body: some View {
        Button {
            BrandHaptics.tick()
            action()
        } label: {
            HStack(spacing: 6) {
                Text("Family or wedding party?")
                    .foregroundStyle(BrandPalette.body)
                HStack(spacing: 4) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Sign in with Apple")
                }
                .foregroundStyle(BrandPalette.goldDeep)
            }
            .font(BrandLabel.font(size: 13, weight: .medium))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Family or wedding party? Sign in with Apple"))
        .accessibilityHint(Text("Keeps your week on every device."))
    }
}

// MARK: - The sheet

/// The short sheet behind the Sign in pill and the guest line: who it's for, what moves
/// across, Apple's own black button and Not now. Closes itself once sign-in lands.
struct AppleSignInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var session = ChatSession.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Eyebrow(text: "For family & the wedding party")
                    .padding(.top, 34)

                Text("Keep your week on every device")
                    .brandFont(.eventTitle)
                    .foregroundStyle(BrandPalette.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)

                GoldRule(width: 46)
                    .padding(.top, 14)

                Text("Your chats, photos, outfits and RSVP move to your Apple ID.")
                    .brandFont(.bodyItalic)
                    .foregroundStyle(BrandPalette.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 14)

                SignInWithAppleButton(.signIn) { request in
                    session.prepare(request)
                } onCompletion: { result in
                    Task { await session.complete(result) }
                }
                // Apple's black button; on a dark sheet Apple asks for the white one.
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .frame(height: 50)
                .frame(maxWidth: 360)
                .clipShape(.rect(cornerRadius: 15, style: .continuous))
                .opacity(session.isSigningIn ? 0.5 : 1)
                .disabled(session.isSigningIn)
                .padding(.top, 26)
                .id(colorScheme)

                if session.isSigningIn {
                    ProgressView()
                        .tint(BrandPalette.goldDeep)
                        .padding(.top, 12)
                }

                if let error = session.signInError {
                    Text(error)
                        .brandFont(.bodySmall)
                        .foregroundStyle(BrandPalette.overdue)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 12)
                        .transition(.opacity)
                }

                Button {
                    BrandHaptics.tick()
                    dismiss()
                } label: {
                    Text("Not now")
                        .font(BrandLabel.font(size: 15, weight: .medium))
                        .foregroundStyle(BrandPalette.body)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(BrandPalette.background.ignoresSafeArea())
        .presentationDetents([.height(350), .large])
        .presentationDragIndicator(.visible)
        .animation(.softFade, value: session.signInError)
        .onAppear { session.signInError = nil }
    }
}
