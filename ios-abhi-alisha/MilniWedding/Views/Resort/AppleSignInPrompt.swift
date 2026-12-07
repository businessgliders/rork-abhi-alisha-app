import AuthenticationServices
import SwiftUI

// MARK: - Header badge

/// Top-right of the My Experience header. Guests see a small white "Sign in" pill with
/// the Apple logo; once signed in with Apple it becomes the person's initials circle.
struct ExperienceAccountBadge: View {
    let isGuest: Bool
    let onSignIn: () -> Void

    @State private var session = ChatSession.shared

    var body: some View {
        if isGuest {
            Button {
                BrandHaptics.tick()
                onSignIn()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 13, weight: .semibold))
                    Text("Sign in")
                        .font(BrandLabel.font(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                }
                .foregroundStyle(Color.black)
                .padding(.horizontal, 13)
                .frame(minHeight: 34)
                .background(Capsule(style: .continuous).fill(Color.white))
                .overlay(Capsule(style: .continuous).stroke(BrandPalette.hairline, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.08), radius: 8, y: 3)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(Text("Sign in with Apple"))
            .accessibilityHint(Text("Keeps your week on every device."))
            .transition(.opacity)
        } else {
            ChatAvatar(initials: SettingsInfo.initials(session), size: 38, showsCrest: session.isFamilyMember)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Signed in with Apple as \(SettingsInfo.name(session))"))
                .transition(.opacity)
        }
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
