import AuthenticationServices
import SwiftUI
import AuthenticationServices

// MARK: - Apple sign-in, our label

/// The real Apple sign-in control carrying our own label: Apple's button stays in the
/// hierarchy and does the work (nearly invisible, still very much tappable), while the
/// visible layer is ours. This keeps the official sign-in plumbing everywhere we want
/// custom wording.
struct AppleSignInGhostButton<Label: View>: View {
    let onRequest: (ASAuthorizationAppleIDRequest) -> Void
    let onCompletion: (Result<ASAuthorization, Error>) -> Void
    var isBusy = false
    @ViewBuilder let label: () -> Label

    var body: some View {
        SignInWithAppleButton(.signIn, onRequest: onRequest, onCompletion: onCompletion)
            .signInWithAppleButtonStyle(.black)
            .frame(maxWidth: .infinity)
            .opacity(0.02)
            .overlay {
                label()
                    .allowsHitTesting(false)
                    .opacity(isBusy ? 0.5 : 1)
                    .accessibilityHidden(true)
            }
            .disabled(isBusy)
    }
}

// MARK: - Save your spot

/// A single quiet line at the bottom of "Your week": family and wedding party sign
/// in with Apple and the week follows them to every device. Guests only; a guest who
/// waves it away never sees it again.
struct SaveYourSpotCard: View {
    @State private var session = ChatSession.shared

    private static let dismissKey = "milni.saveSpot.dismissed"
    private static let legacyDismissKey = "milni.saveSpot.hiddenUntil"

    /// True once the guest has dismissed the line for good — or during the old
    /// fourteen-day cooldown left over from earlier versions.
    static var isHidden: Bool {
        if UserDefaults.standard.bool(forKey: dismissKey) { return true }
        if let until = UserDefaults.standard.object(forKey: legacyDismissKey) as? Date, until > Date() {
            return true
        }
        return false
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                AppleSignInGhostButton(
                    onRequest: { session.prepare($0) },
                    onCompletion: { result in
                        Task { await session.complete(result) }
                    },
                    isBusy: session.isSigningIn
                ) {
                    HStack(spacing: 8) {
                        Image(systemName: "apple.logo")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(BrandPalette.ink)
                        Text("Family or wedding party? Sign in to keep your week on every device")
                            .font(BrandLabel.font(size: 12.5, weight: .regular))
                            .foregroundStyle(BrandPalette.ink)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        ExperienceChevron()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
                }

                Button {
                    BrandHaptics.tick()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(BrandPalette.body)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(BrandPalette.hairline.opacity(0.5)))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(Text("Dismiss. Won't show again."))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(BrandPalette.hairline, lineWidth: 1)
            )

            if let error = session.signInError {
                Text(error)
                    .font(BrandLabel.font(size: 12, weight: .regular))
                    .foregroundStyle(BrandPalette.overdue)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
    }

    private func dismiss() {
        UserDefaults.standard.set(true, forKey: Self.dismissKey)
    }
}

// MARK: - Feature tiles

/// The guest's week as a two-by-two of small living cards — outfits, questions,
/// packing, a toast. Each icon carries a slow, gentle loop that stops the moment
/// Reduce Motion is on.
struct ExperienceTiles: View {
    var onOutfits: () -> Void
    var onQuestions: () -> Void
    var onPacking: () -> Void
    var onToast: () -> Void

    @Environment(ContentStore.self) private var content
    @Environment(ScheduleStore.self) private var schedule
    @State private var outfits = OutfitStore.shared

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            ExperienceTile(
                title: "My Outfits",
                subtitle: outfitsSubtitle,
                icon: { TileIcon(kind: .outfits) },
                action: onOutfits
            )
            ExperienceTile(
                title: "Questions",
                subtitle: questionsSubtitle,
                icon: { TileIcon(kind: .questions) },
                action: onQuestions
            )
            ExperienceTile(
                title: "Packing list",
                subtitle: "Made from your events, dress codes and the forecast.",
                icon: { TileIcon(kind: .packing) },
                action: onPacking
            )
            ExperienceTile(
                title: "A toast",
                subtitle: "A few words for the day, drafted privately on your phone.",
                icon: { TileIcon(kind: .toast) },
                action: onToast
            )
        }
        .task {
            outfits.syncUser()
        }
    }

    private var outfitsSubtitle: String {
        let events = schedule.events.filter { $0.isActive != false && !$0.isFarewell }
        let total = max(events.count * OutfitCategory.allCases.count, 1)
        let filled = events.reduce(0) { $0 + outfits.filledSlots(for: $1.id) }
        return filled == 0
            ? "Plan your look for every celebration."
            : "\(filled) of \(total) pieces planned."
    }

    private var questionsSubtitle: String {
        let count = content.faqs.count
        return count == 0
            ? "Travel, payments and more."
            : "\(count) answers, all searchable."
    }
}

private struct ExperienceTile<Icon: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void

    var body: some View {
        Button {
            BrandHaptics.soft()
            action()
        } label: {
            MatteCard(cornerRadius: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    icon()
                        .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(title)
                            .brandFont(.bodyText)
                            .foregroundStyle(BrandPalette.ink)
                        Text(subtitle)
                            .brandFont(.bodySmall)
                            .foregroundStyle(BrandPalette.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(minHeight: 132, alignment: .topLeading)
            }
        }
        .buttonStyle(PressableStyle())
    }
}

// MARK: - Tile icons

/// A gold coin with a symbol that breathes: the hanger sways, the bubble bobs, the
/// packing ring fills, the glasses clink. Loops run 2.5–3.5 seconds and never run at
/// all under Reduce Motion.
struct TileIcon: View {
    enum Kind { case outfits, questions, packing, toast }

    let kind: Kind

    @State private var moving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(BrandPalette.gold.opacity(0.1))
            icon
        }
        .frame(width: 46, height: 46)
        .onAppear(perform: start)
        .accessibilityHidden(true)
    }

    private func start() {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { moving = true }
    }

    @ViewBuilder
    private var icon: some View {
        switch kind {
        case .outfits:
            Image(systemName: "tshirt")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(BrandPalette.goldDeep)
                .rotationEffect(.degrees(moving ? 7 : -7), anchor: .top)

        case .questions:
            Image(systemName: "questionmark.bubble")
                .font(.system(size: 17, weight: .light))
                .foregroundStyle(BrandPalette.goldDeep)
                .offset(y: moving ? -3 : 3)

        case .packing:
            ZStack {
                Circle()
                    .stroke(BrandPalette.hairline, lineWidth: 2)
                Circle()
                    .trim(from: 0, to: moving ? 0.85 : 0.12)
                    .stroke(BrandPalette.gold, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "suitcase")
                    .font(.system(size: 12, weight: .light))
                    .foregroundStyle(BrandPalette.goldDeep)
            }
            .frame(width: 24, height: 24)

        case .toast:
            ZStack {
                Image(systemName: "wineglass")
                    .font(.system(size: 17, weight: .light))
                    .foregroundStyle(BrandPalette.goldDeep)
                    .rotationEffect(.degrees(moving ? 9 : -9), anchor: .bottom)
                Image(systemName: "sparkles")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(BrandPalette.gold)
                    .offset(x: 12, y: -12)
                    .opacity(moving ? 1 : 0.25)
            }
        }
    }
}
