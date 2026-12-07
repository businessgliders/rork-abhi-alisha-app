import AuthenticationServices
import SwiftUI
import UIKit

// MARK: - Apple sign-in, started from our own buttons

/// Starts Sign in with Apple from any ordinary button. It asks `ChatSession` to prepare
/// the request (scopes and the hashed one-time nonce) and hands the answer back to
/// `ChatSession.complete`, so the sign-in, link and merge logic stays in one place.
@MainActor
final class AppleSignInLauncher: NSObject {
    static let shared = AppleSignInLauncher()

    /// The request in flight; a second tap while Apple's sheet is up does nothing.
    private var controller: ASAuthorizationController?
    /// Captured when the request starts, so Apple's sheet always has a window.
    private var anchor = ASPresentationAnchor()

    var isRunning: Bool { controller != nil }

    func start(session: ChatSession? = nil) {
        let session = session ?? .shared
        guard controller == nil, !session.isSigningIn else { return }
        let request = ASAuthorizationAppleIDProvider().createRequest()
        session.prepare(request)
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        anchor = Self.keyWindow() ?? ASPresentationAnchor()
        self.controller = controller
        controller.performRequests()
    }

    private func finish(_ result: Result<ASAuthorization, Error>) {
        controller = nil
        Task { await ChatSession.shared.complete(result) }
    }

    private static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }
}

extension AppleSignInLauncher: ASAuthorizationControllerDelegate {
    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        finish(.success(authorization))
    }

    func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: Error
    ) {
        finish(.failure(error))
    }
}

extension AppleSignInLauncher: ASAuthorizationControllerPresentationContextProviding {
    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        anchor
    }
}

// MARK: - The button

/// An ordinary SwiftUI button, with any label, that starts Sign in with Apple. Used for
/// every custom-worded Apple entry point (join flow, My Experience, Settings → Account);
/// places that show Apple's own black button keep `SignInWithAppleButton`.
struct AppleSignInLinkButton<Label: View>: View {
    @State private var session = ChatSession.shared
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button {
            BrandHaptics.tick()
            AppleSignInLauncher.shared.start(session: session)
        } label: {
            label()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .opacity(session.isSigningIn ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(session.isSigningIn)
    }
}
