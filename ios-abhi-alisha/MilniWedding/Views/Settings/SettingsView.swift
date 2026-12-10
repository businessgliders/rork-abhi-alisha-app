import SwiftUI
import UIKit

// MARK: - Appearance preference

/// The look of the app on this phone: follow the phone's own setting, or force light or
/// dark. Kept on the phone. Themes with a look of their own (Midnight) keep it.
nonisolated enum AppearancePreference {
    static let key = "milni.appearance"

    static var raw: String {
        get { UserDefaults.standard.string(forKey: key) ?? "system" }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    /// `nil` means "follow the phone".
    static func scheme(for rawValue: String) -> ColorScheme? {
        switch rawValue {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    /// The phone's own light or dark setting, read from the screen so the app's own
    /// choice never colours it.
    @MainActor static func phoneScheme() -> ColorScheme {
        let scene = UIApplication.shared.connectedScenes.first { $0 is UIWindowScene } as? UIWindowScene
        return scene?.screen.traitCollection.userInterfaceStyle == .dark ? .dark : .light
    }
}

/// The phone's light or dark setting, kept current while Milni is open (Control
/// Centre, Auto at sunset) rather than only when Milni comes back to the front.
/// SwiftUI pins the app's chosen look on the whole scene, so nothing inside the app
/// hears the phone change; only the screen reports it. It is read once a second
/// while Milni is in front, which costs next to nothing.
@MainActor @Observable final class PhoneAppearance {
    static let shared = PhoneAppearance()

    private(set) var scheme: ColorScheme = AppearancePreference.phoneScheme()
    @ObservationIgnored private var timer: Timer?

    private init() {}

    /// Re-reads the phone now and keeps reading while the app is active.
    func refresh() {
        update()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { PhoneAppearance.shared.update() }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Stops reading while Milni is in the background.
    func pause() {
        timer?.invalidate()
        timer = nil
    }

    private func update() {
        let now = AppearancePreference.phoneScheme()
        if now != scheme { scheme = now }
    }
}

/// The pages Settings pushes. One stack, so every page gets the system back button
/// and the swipe back.
enum SettingsRoute: Hashable {
    case account, weddings, notifications, appearance, privacy, storage, help
    case about, blocked, reports
}

/// Settings: a short root of rows, each opening its own page — Account, Your weddings,
/// Notifications, Appearance, Privacy & safety, Storage, Help & legal.
struct SettingsView: View {
    /// Shown as a tab of the app (build 37) rather than as a cover: no close button,
    /// room for the tab bar, and "close" returns to the Settings root.
    var isTab = false

    @Environment(\.dismiss) private var dismiss

    @State private var session = ChatSession.shared
    private let context = WeddingContext.shared

    @AppStorage(AppearancePreference.key) private var appearance: String = "system"
    @State private var path: [SettingsRoute] = []
    @State private var cacheBytes = SettingsCache.totalBytes()
    @State private var isShowingSignIn = false
    /// "Saved. Your week now follows your Apple ID." after a guest signs in.
    @State private var savedToast: String?

    private var isGuest: Bool { session.isAnonymous || !session.isSignedIn }

    var body: some View {
        if isTab {
            stack
        } else {
            stack
                // Set here as well as on the root: a cover already on screen doesn't
                // always pick up a change made from inside it.
                .preferredColorScheme(context.colorScheme
                    ?? AppearancePreference.scheme(for: appearance)
                    ?? PhoneAppearance.shared.scheme)
        }
    }

    private var stack: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header

                    profileCard
                        .padding(.top, 28)

                    SettingsCard {
                        SettingsLink(route: .weddings, symbol: "heart", title: "Your weddings",
                                     value: "\(max(context.myWeddings.count, 1))")
                    }
                    .padding(.top, 26)

                    SettingsCard {
                        SettingsLink(route: .notifications, symbol: "bell", title: "Notifications")
                        SettingsDivider()
                        SettingsLink(route: .appearance, symbol: "circle.lefthalf.filled", title: "Appearance",
                                     value: SettingsInfo.appearanceName(appearance))
                    }
                    .padding(.top, 26)

                    SettingsCard {
                        SettingsLink(route: .privacy, symbol: "hand.raised", title: "Privacy & safety")
                        SettingsDivider()
                        SettingsLink(route: .storage, symbol: "internaldrive", title: "Storage",
                                     value: SettingsCache.formatted(cacheBytes))
                    }
                    .padding(.top, 26)

                    SettingsCard {
                        SettingsLink(route: .help, symbol: "questionmark.circle", title: "Help & legal")
                    }
                    .padding(.top, 26)

                    Text("Milni · version \(SettingsInfo.versionLine)")
                        .font(BrandLabel.font(size: 11, weight: .medium))
                        .tracking(0.6)
                        .foregroundStyle(BrandPalette.body.opacity(0.7))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 40)
                        .accessibilityLabel("Milni version \(SettingsInfo.versionLine)")
                }
                .padding(.horizontal, 20)
                .padding(.top, ScreenChrome.contentReserve)
                .padding(.bottom, 48)
                .readableWidth()
            }
            .scrollIndicators(.hidden)
            .safeAreaPadding(.bottom, barClearance)
            .background(BrandPalette.background.ignoresSafeArea())
            // The root keeps its own header; pushed pages get the system bar.
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingsRoute.self) { route in
                page(route)
                    .safeAreaPadding(.bottom, barClearance)
            }
            .onAppear { cacheBytes = SettingsCache.totalBytes() }
        }
        .tint(BrandPalette.goldDeep)
        .sheet(isPresented: $isShowingSignIn) {
            AppleSignInSheet()
        }
        .overlay(alignment: .top) {
            if let savedToast {
                ChatToast(text: savedToast)
                    .padding(.top, 8)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.calm, value: isGuest)
        .onChange(of: isGuest) { wasGuest, isGuestNow in
            // Sign-in landed: close the sheet and say so.
            guard wasGuest, !isGuestNow else { return }
            isShowingSignIn = false
            withAnimation(.calm) { savedToast = String(localized: "Saved. Your week now follows your Apple ID.") }
            Task {
                try? await Task.sleep(for: .seconds(3.5))
                withAnimation(.calm) { savedToast = nil }
            }
        }
    }

    /// As a tab, every page (pushed ones too) keeps clear of the floating bar.
    private var barClearance: CGFloat {
        isTab ? FloatingTabBar.contentReserve : 0
    }

    /// Leaves Settings: a cover closes; the tab goes back to its root page.
    private func close() {
        if isTab { path = [] } else { dismiss() }
    }

    @ViewBuilder
    private func page(_ route: SettingsRoute) -> some View {
        switch route {
        case .account: SettingsAccountPage()
        case .weddings:
            WeddingSwitcherSheet(pageTitle: "Your weddings", closeSettings: { close() })
                .chatPageNavigation()
        case .notifications: SettingsNotificationsPage()
        case .appearance: SettingsAppearancePage()
        case .privacy: SettingsPrivacyPage()
        case .storage: SettingsStoragePage()
        case .help: SettingsHelpPage()
        case .about: SettingsAboutPage()
        case .blocked: BlockedPeopleView().chatPageNavigation()
        case .reports: ReportsView().chatPageNavigation()
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "This phone")
                Text("Settings")
                    .brandFont(.screenTitle)
                    .foregroundStyle(BrandPalette.ink)
                GoldRule(width: 58, alignment: .leading)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !isTab {
                Button {
                    BrandHaptics.soft()
                    close()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(BrandPalette.goldDeep)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(BrandPalette.card).padding(4))
                        .overlay(Circle().stroke(BrandPalette.hairline, lineWidth: 1).padding(4))
                }
                .accessibilityLabel("Close settings")
            }
        }
    }

    // MARK: Profile card

    /// Who is on this phone, with Sign in with Apple inside the same card for a guest:
    /// the one place in Settings it is offered.
    private var profileCard: some View {
        MatteCard(cornerRadius: 22) {
            VStack(spacing: 0) {
                NavigationLink(value: SettingsRoute.account) {
                    HStack(spacing: 14) {
                        ChatAvatar(initials: SettingsInfo.initials(session), size: 54, showsCrest: session.isFamilyMember)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(SettingsInfo.name(session))
                                .brandFont(.bodyText)
                                .foregroundStyle(BrandPalette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(isGuest ? "Guest on this phone" : "Signed in with Apple")
                                .brandFont(.bodySmall)
                                .foregroundStyle(BrandPalette.body)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .multilineTextAlignment(.leading)

                        Spacer(minLength: 6)
                        ExperienceChevron()
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens Account")

                if isGuest {
                    Rectangle()
                        .fill(BrandPalette.gold.opacity(0.18))
                        .frame(height: 0.75)
                        .padding(.horizontal, 18)

                    Button {
                        BrandHaptics.tick()
                        isShowingSignIn = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "apple.logo")
                                .font(.system(size: 15, weight: .regular))
                                .foregroundStyle(BrandPalette.ink)
                            Text("Sign in with Apple")
                                .brandFont(.bodySmall)
                                .foregroundStyle(BrandPalette.ink)
                            Spacer(minLength: 6)
                            Text("For family")
                                .brandFont(.bodySmall)
                                .foregroundStyle(BrandPalette.body)
                            ExperienceChevron()
                        }
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("For family and the wedding party. Keeps your week on every device.")
                    .transition(.opacity)
                }
            }
        }
    }
}

// MARK: - Shared pieces

/// Names, versions and links the Settings pages share.
enum SettingsInfo {
    static func name(_ session: ChatSession) -> String {
        let name = session.me?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "Guest" : name
    }

    static func initials(_ session: ChatSession) -> String {
        let letters = name(session).split(separator: " ").prefix(2).compactMap(\.first)
        let joined = String(letters).uppercased()
        return joined.isEmpty ? "?" : joined
    }

    static func appearanceName(_ raw: String) -> String {
        switch raw {
        case "light": return "Light"
        case "dark": return "Dark"
        default: return "System"
        }
    }

    static var versionLine: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }

    static let privacyURL = URL(string: "https://milniapp.com/privacy")!
    /// Apple's standard licence agreement, which applies until Milni has its own terms.
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static var problemReportURL: URL {
        let details = "app=\(versionLine); ios=\(UIDevice.current.systemVersion); model=\(UIDevice.current.model)"
        let subject = "Milni problem report"
        let body = "What happened? \n\n\n— \(details)"
        let query = "subject=\(mailEncoded(subject))&body=\(mailEncoded(body))"
        return URL(string: "mailto:gurpreen@businessgliders.com?\(query)")!
    }

    private static func mailEncoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text
    }
}

/// A pushed Settings page: a calm title, then cards with their footers.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .brandFont(.eventTitle)
                    .foregroundStyle(BrandPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                GoldRule(width: 48, alignment: .leading)
                    .padding(.top, 8)
                    .padding(.bottom, 8)

                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 48)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(BrandPalette.background.ignoresSafeArea())
        .chatPageNavigation()
    }
}

/// A group of rows on one matte card, with a footer underneath when it needs explaining.
struct SettingsCard<Content: View>: View {
    var heading: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let heading {
                Text(heading)
                    .font(BrandLabel.font(size: 11, weight: .semibold))
                    .tracking(1.6)
                    .textCase(.uppercase)
                    .foregroundStyle(BrandPalette.goldDeep)
                    .padding(.horizontal, 6)
                    .accessibilityAddTraits(.isHeader)
            }
            MatteCard(cornerRadius: 20) {
                VStack(spacing: 0) { content }
            }
            if let footer {
                Text(footer)
                    .brandFont(.bodySmall)
                    .foregroundStyle(BrandPalette.body)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
        }
        .padding(.top, 18)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle()
            .fill(BrandPalette.hairline)
            .frame(height: 1)
            .padding(.leading, 62)
    }
}

/// One row's look: icon, a title that wraps rather than truncates, an optional value,
/// and whatever sits at the end. At least 54 pt tall.
struct SettingsRowLabel<Trailing: View>: View {
    var symbol: String?
    let title: String
    var value: String? = nil
    var tint: Color = BrandPalette.ink
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            if let symbol {
                Image(systemName: symbol)
                    .symbolVariant(.none)
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(tint == BrandPalette.ink ? BrandPalette.goldDeep : tint)
                    .frame(width: 32, height: 32)
                    .overlay(Circle().stroke((tint == BrandPalette.ink ? BrandPalette.gold : tint).opacity(0.45), lineWidth: 1))
                    .accessibilityHidden(true)
            }
            Text(title)
                .brandFont(.bodyText)
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .brandFont(.bodySmall)
                    .foregroundStyle(BrandPalette.body)
                    .multilineTextAlignment(.trailing)
            }
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// A row that pushes another Settings page.
struct SettingsLink: View {
    let route: SettingsRoute
    var symbol: String?
    let title: String
    var value: String? = nil

    var body: some View {
        NavigationLink(value: route) {
            SettingsRowLabel(symbol: symbol, title: title, value: value) { ExperienceChevron() }
        }
        .buttonStyle(.plain)
    }
}

/// A row that does something on tap: opens a link, clears the cache, asks to confirm.
struct SettingsButtonRow<Trailing: View>: View {
    var symbol: String?
    let title: String
    var value: String? = nil
    var tint: Color = BrandPalette.ink
    let action: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Button {
            BrandHaptics.soft()
            action()
        } label: {
            SettingsRowLabel(symbol: symbol, title: title, value: value, tint: tint) { trailing }
        }
        .buttonStyle(.plain)
    }
}

extension SettingsButtonRow where Trailing == EmptyView {
    init(symbol: String? = nil, title: String, value: String? = nil, tint: Color = BrandPalette.ink, action: @escaping () -> Void) {
        self.init(symbol: symbol, title: title, value: value, tint: tint, action: action) { EmptyView() }
    }
}

// MARK: - Look segment picker

/// The Light/Dark/System switch, drawn by hand: a capsule track with a sliding gold
/// pill. The system segmented control turns illegible on dark themes — the gold pill
/// with ink text reads everywhere, including in the host's Look preview.
struct LookSegmentPicker: View {
    let options: [(value: String, label: String)]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    guard option.value != selection else { return }
                    BrandHaptics.tick()
                    withAnimation(.calm) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(BrandLabel.font(size: 13, weight: selected ? .semibold : .regular))
                        .foregroundStyle(selected ? Milni.midnight : BrandPalette.body)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            Capsule()
                                .fill(Milni.gold)
                                .opacity(selected ? 1 : 0)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(BrandPalette.hairline.opacity(0.35)))
        .animation(.calm, value: selection)
    }
}

// MARK: - Cache measuring

/// Reads and clears the app's own caches folder: the photograph cache inside it, the
/// saved copies of schedules and content, and everything else iOS lets us keep there.
enum SettingsCache {
    static func cachesDirectory() -> URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    }

    static func totalBytes() -> Int64 {
        guard let caches = cachesDirectory() else { return 0 }
        return directorySize(caches)
    }

    static func clear() {
        guard let caches = cachesDirectory() else { return }
        removeContents(of: caches)
    }

    static func removeContents(of directory: URL) {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return }
        for item in items {
            try? fm.removeItem(at: item)
        }
    }

    private static func directorySize(_ directory: URL) -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]
        ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }

    static func formatted(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
