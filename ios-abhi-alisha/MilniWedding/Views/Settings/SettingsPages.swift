import SwiftUI
import UIKit

// MARK: - Account

/// Name, sign-in, sign out and delete. Every explanation sits under its card.
struct SettingsAccountPage: View {
    @State private var session = ChatSession.shared
    @State private var name = ""
    @State private var isSaving = false
    @State private var saveNote: String?
    @State private var isConfirmingSignOut = false
    @State private var isConfirmingDelete = false
    @FocusState private var isNameFocused: Bool

    private var isGuest: Bool { session.isAnonymous || !session.isSignedIn }
    private var savedName: String { session.me?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canSave: Bool { session.me != nil && !trimmed.isEmpty && trimmed != savedName && !isSaving }

    var body: some View {
        SettingsPage(title: "Account") {
            SettingsCard(heading: "Name",
                         footer: saveNote ?? "The name the family sees in the chat and on your photos.") {
                HStack(spacing: 12) {
                    TextField("Your name", text: $name)
                        .brandFont(.bodyText)
                        .foregroundStyle(BrandPalette.ink)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .focused($isNameFocused)
                        .disabled(session.me == nil)
                        .onSubmit { Task { await save() } }

                    if canSave {
                        Button {
                            Task { await save() }
                        } label: {
                            Text("Save")
                                .font(BrandLabel.font(size: 13, weight: .semibold))
                                .foregroundStyle(Milni.midnight)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 34)
                                .background(Capsule().fill(Milni.gold))
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                .animation(.softFade, value: canSave)
            }

            if isGuest {
                SettingsCard(heading: "Sign-in",
                             footer: "You're a guest on this phone. Family or wedding party? Sign in with Apple to keep your week, chats and photos on every device.") {
                    AppleSignInLinkButton {
                        SettingsRowLabel(symbol: "apple.logo", title: "Sign in with Apple") { ExperienceChevron() }
                    }
                }
            } else {
                SettingsCard(heading: "Sign-in") {
                    SettingsRowLabel(symbol: "apple.logo", title: "Signed in with Apple") {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(BrandPalette.goldDeep)
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            SettingsCard(footer: isGuest
                         ? "Signing out forgets you on this phone. Your messages stay in the chat; to come back as you, you'll need the wedding code."
                         : "You can sign in again any time with Apple. Your messages stay in the chat.") {
                SettingsButtonRow(symbol: "rectangle.portrait.and.arrow.right", title: "Sign out") {
                    isConfirmingSignOut = true
                }
            }

            SettingsCard(footer: "Removes your name and every chat message, permanently. If you host a wedding, hand it over or delete it in the Couple's area first.") {
                SettingsButtonRow(symbol: "trash", title: "Delete account", tint: BrandPalette.overdue) {
                    isConfirmingDelete = true
                }
            }
        }
        .onAppear { if name.isEmpty { name = savedName } }
        .chatAccountDialogs(isConfirmingSignOut: $isConfirmingSignOut, isConfirmingDelete: $isConfirmingDelete)
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        isNameFocused = false
        let ok = await session.saveName(trimmed)
        saveNote = ok ? "Saved. The family now sees \(trimmed)." : "Your name couldn't be saved. Check your connection and try again."
        if ok { name = trimmed }
    }
}

// MARK: - Notifications

/// On-phone notification preferences. iOS itself decides what reaches the Lock Screen;
/// these choose what Milni shows while it's open.
nonisolated enum NotificationPrefs {
    private static let announcementsKey = "milni.notify.announcements"
    private static let chatKey = "milni.notify.chat"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: WeddingGroup.identifier) ?? .standard
    }

    static var announcements: Bool {
        get { defaults.object(forKey: announcementsKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: announcementsKey) }
    }

    static var chat: Bool {
        get { defaults.object(forKey: chatKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: chatKey) }
    }
}

struct SettingsNotificationsPage: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var announcements = NotificationPrefs.announcements
    @State private var chat = NotificationPrefs.chat
    @State private var liveActivities = EventActivityController.shared.areActivitiesEnabled
    @State private var pushOn = PushRegistrar.shared.isEnabled

    var body: some View {
        SettingsPage(title: "Notifications") {
            SettingsCard(footer: pushOn
                         ? "Milni can send this phone notifications. Change that in iOS Settings."
                         : "Notifications are off for Milni. Turn them on in iOS Settings to hear about schedule changes.") {
                SettingsButtonRow(symbol: "bell", title: "Allow notifications", action: openSystemSettings) {
                    ExperienceStatusPill(text: pushOn ? "On" : "Off", isOn: pushOn)
                }
            }

            SettingsCard(footer: "Choose what shows while Milni is open. To quiet one wedding, tap it in Your weddings.") {
                toggleRow(symbol: "megaphone", title: "Announcements", isOn: $announcements)
                SettingsDivider()
                toggleRow(symbol: "bubble.left.and.bubble.right", title: "Chat messages", isOn: $chat)
            }

            SettingsCard(footer: liveActivities
                             ? "Each celebration counts down on your Lock Screen an hour before it begins."
                             : "Turn on Live Activities for Milni in iOS Settings to see each celebration count down.") {
                SettingsButtonRow(symbol: "platter.filled.bottom.iphone", title: "Lock Screen countdown", action: openSystemSettings) {
                    ExperienceStatusPill(text: liveActivities ? "On" : "Off", isOn: liveActivities)
                }
            }
        }
        .onChange(of: announcements) { _, on in NotificationPrefs.announcements = on }
        .onChange(of: chat) { _, on in NotificationPrefs.chat = on }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            liveActivities = EventActivityController.shared.areActivitiesEnabled
            pushOn = PushRegistrar.shared.isEnabled
        }
    }

    private func toggleRow(symbol: String, title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            SettingsRowLabel(symbol: symbol, title: title) { EmptyView() }
                .padding(.trailing, -16)
        }
        .tint(BrandPalette.goldDeep)
        .padding(.trailing, 16)
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

// MARK: - Appearance

struct SettingsAppearancePage: View {
    @AppStorage(AppearancePreference.key) private var appearance: String = "system"

    private let options: [(value: String, label: String, symbol: String)] = [
        ("system", "System", "iphone"),
        ("light", "Light", "sun.max"),
        ("dark", "Dark", "moon")
    ]

    var body: some View {
        SettingsPage(title: "Appearance") {
            SettingsCard(footer: "System follows your phone. Themes with a look of their own keep it.") {
                ForEach(Array(options.enumerated()), id: \.element.value) { index, option in
                    if index > 0 { SettingsDivider() }
                    SettingsButtonRow(symbol: option.symbol, title: option.label) {
                        BrandHaptics.tick()
                        appearance = option.value
                    } trailing: {
                        if appearance == option.value {
                            Image(systemName: "checkmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(BrandPalette.goldDeep)
                        }
                    }
                    .accessibilityAddTraits(appearance == option.value ? [.isSelected] : [])
                }
            }
        }
    }
}

// MARK: - Privacy & safety

struct SettingsPrivacyPage: View {
    @Environment(\.openURL) private var openURL
    @State private var session = ChatSession.shared
    @State private var photoReports = PhotoReportStore.shared

    var body: some View {
        SettingsPage(title: "Privacy & safety") {
            SettingsCard(footer: "People you block can't reach you, and you won't see their messages or photos.") {
                SettingsLink(route: .blocked, symbol: "hand.raised", title: "Blocked people")
            }

            if session.isAdmin {
                SettingsCard(footer: "Messages and photos guests reported in this wedding.") {
                    NavigationLink(value: SettingsRoute.reports) {
                        SettingsRowLabel(symbol: "flag", title: "Reports") {
                            if photoReports.openCount > 0 {
                                OpenReportsBadge(count: photoReports.openCount)
                            }
                            ExperienceChevron()
                        }
                    }
                    .buttonStyle(.plain)
                }
                .task { await photoReports.refresh() }
            }

            SettingsCard(footer: "What Milni keeps, and what it never does.") {
                SettingsButtonRow(symbol: "lock.shield", title: "Privacy policy") {
                    openURL(SettingsInfo.privacyURL)
                } trailing: { ExternalMark() }
            }
        }
    }
}

// MARK: - Storage

struct SettingsStoragePage: View {
    @State private var cacheBytes = SettingsCache.totalBytes()
    @State private var freedBytes: Int64 = 0
    @State private var isConfirmingReset = false
    @State private var isResetting = false

    var body: some View {
        SettingsPage(title: "Storage") {
            SettingsCard(footer: freedBytes > 0
                         ? "Freed \(SettingsCache.formatted(freedBytes)). Photos download again when you open them."
                         : "Photographs and saved copies of the schedule. You stay signed in.") {
                SettingsButtonRow(symbol: "arrow.down.circle", title: "Clear cache",
                                  value: SettingsCache.formatted(cacheBytes)) {
                    Task { await clearCache() }
                }
            }

            SettingsCard(footer: "Signs you out and forgets every wedding, draft and saved answer on this phone. Nothing is removed from the weddings themselves.") {
                SettingsButtonRow(symbol: "arrow.counterclockwise", title: "Reset app on this phone", tint: BrandPalette.overdue) {
                    isConfirmingReset = true
                }
            }
        }
        .overlay {
            if isResetting {
                ZStack {
                    BrandPalette.background.opacity(0.92).ignoresSafeArea()
                    VStack(spacing: 18) {
                        BreathingCrest(width: 92)
                        Text("Putting everything away")
                            .brandFont(.bodyItalic)
                            .foregroundStyle(BrandPalette.body)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.softFade, value: isResetting)
        .animation(.softFade, value: freedBytes)
        .alert("Reset Milni on this phone?", isPresented: $isConfirmingReset) {
            Button("Reset", role: .destructive) {
                Task {
                    isResetting = true
                    await AccountDeletion.shared.wipePhoneState()
                    isResetting = false
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You'll be signed out and this phone will forget every wedding, draft and saved answer. Nothing is removed from the weddings themselves. To come back, sign in again and use your wedding code.")
        }
    }

    private func clearCache() async {
        URLCache.shared.removeAllCachedResponses()
        await ImageCache.shared.clearAll()
        let before = cacheBytes
        SettingsCache.clear()
        cacheBytes = SettingsCache.totalBytes()
        freedBytes = max(before - cacheBytes, 1)
    }
}

// MARK: - Help & legal

struct SettingsHelpPage: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        SettingsPage(title: "Help & legal") {
            SettingsCard(footer: "Opens an email with your app version and phone model filled in.") {
                SettingsButtonRow(symbol: "ladybug", title: "Report a problem") {
                    openURL(SettingsInfo.problemReportURL)
                } trailing: { ExternalMark() }
            }

            SettingsCard {
                SettingsButtonRow(symbol: "lock.shield", title: "Privacy policy") {
                    openURL(SettingsInfo.privacyURL)
                } trailing: { ExternalMark() }
                SettingsDivider()
                SettingsButtonRow(symbol: "doc.text", title: "Terms") {
                    openURL(SettingsInfo.termsURL)
                } trailing: { ExternalMark() }
                SettingsDivider()
                SettingsLink(route: .about, symbol: "info.circle", title: "About Milni")
            }
        }
    }
}

struct SettingsAboutPage: View {
    var body: some View {
        SettingsPage(title: "About Milni") {
            VStack(alignment: .leading, spacing: 14) {
                Text("Milni keeps a wedding in one place: the schedule, the chat, the photographs and your own week, for the couple and everyone they invite.")
                    .brandFont(.bodyText)
                    .foregroundStyle(BrandPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Version \(SettingsInfo.versionLine)")
                    .brandFont(.bodySmall)
                    .foregroundStyle(BrandPalette.body)
            }
            .padding(.top, 18)
        }
    }
}

/// The small arrow that says a row leaves the app.
private struct ExternalMark: View {
    var body: some View {
        Image(systemName: "arrow.up.right")
            .font(.system(size: 11, weight: .light))
            .foregroundStyle(BrandPalette.gold)
            .accessibilityHidden(true)
    }
}
