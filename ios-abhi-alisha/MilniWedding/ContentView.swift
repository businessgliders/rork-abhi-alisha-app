import CoreSpotlight
import SwiftUI

/// Root shell: the five sections stay alive behind a floating Liquid Glass tab bar,
/// so content scrolls beneath the glass and each screen keeps its own state.
/// Home's crest is held here, lit over the photograph; every other screen carries its
/// own crest inside the page, so it moves with the header rather than over it.
///
/// Light and dark are left entirely to iOS: nothing here forces a colour scheme, so
/// the palette follows the phone's own setting the moment it changes.
struct WeddingShell: View {
    @State private var store = ScheduleStore()
    @State private var content = ContentStore()
    @State private var updates = NotificationsStore.shared
    @State private var router = DeepLinkRouter.shared
    @State private var push = PushRegistrar.shared
    @State private var chat = ChatStore.shared
    @State private var announcementDraft = AnnouncementDraft.shared
    @State private var admin = AdminSession()
    @State private var areaRequest = AdminSession.request
    @State private var selection: AppTab = .home
    @State private var sidebarVisibility: NavigationSplitViewVisibility = .all
    /// How far Home's sheet has risen, so the pills above it can fade away.
    @State private var homeCoverage: CGFloat = 0
    /// Settings opens over everything (build 38): from My Week on the iPhone, from
    /// the sidebar on the Duo. Never a page inside the split view, whose own stack
    /// swallowed Settings' links.
    @State private var isShowingSettings = false

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        @Bindable var push = push
        @Bindable var admin = admin

        Group {
            if horizontalSizeClass == .regular {
                sidebarLayout
            } else {
                barLayout
            }
        }
        .sheet(isPresented: $push.isExplainerPresented) {
            NotificationExplainerSheet()
                .environment(push)
        }
        .fullScreenCover(isPresented: $admin.isAdminPresented) {
            CoupleAreaView()
                .environment(store)
                .environment(content)
                .environment(admin)
                .screenshotFixtureMarkers()
        }
        .fullScreenCover(isPresented: $router.isNotificationsPresented) {
            NotificationsView()
                .environment(updates)
        }
        .fullScreenCover(isPresented: Binding(
            get: { router.pendingOutfitEventID != nil },
            set: { if !$0 { router.pendingOutfitEventID = nil } }
        )) {
            if let eventID = router.pendingOutfitEventID {
                NavigationStack {
                    OutfitLookView(eventID: eventID)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Close") { router.pendingOutfitEventID = nil }
                            }
                        }
                }
                .environment(store)
            }
        }
        .tint(BrandPalette.goldDeep)
        .environment(store)
        .environment(content)
        .environment(updates)
        .environment(router)
        .environment(push)
        .environment(admin)
        .onOpenURL { url in
            // Join links are handled by the root gate.
            guard WeddingContext.joinCode(from: url) == nil,
                  WeddingContext.cohostCode(from: url) == nil else { return }
            // Where a tap on a widget, the Live Activity, or the Control Centre control
            // lands.
            guard let tab = router.handle(url) else { return }
            // The link can name a wedding other than the one on screen. Switch to it
            // first, then land: the route is held while the switch runs, and the
            // destination screen keeps its pending target until its events have loaded.
            if let weddingID = WeddingGroup.Link.weddingID(from: url),
               weddingID.lowercased() != WeddingContext.shared.weddingID.lowercased() {
                Task {
                    await WeddingContext.shared.prepareForPush(weddingID: weddingID)
                    withAnimation(.calm) { selection = tab }
                }
                return
            }
            withAnimation(.calm) { selection = tab }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if WeddingContext.shared.isSample {
                SampleWeddingBanner()
            }
        }
        .onChange(of: router.pending) { _, _ in
            openPendingLanding()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                push.applicationDidBecomeActive()
                ChatSession.shared.applicationDidBecomeActive()
                WeddingPhotoStore.shared.resumeUploads()
            }
        }
        .onAppear(perform: openPendingLanding)
        .onAppear { admin.consumeRequest() }
        .onChange(of: store.events) { _, _ in reindexSpotlight() }
        .onChange(of: content.faqs) { _, _ in reindexSpotlight() }
        .onChange(of: updates.records) { _, _ in reindexSpotlight() }
        .onAppear(perform: reindexSpotlight)
        .onChange(of: areaRequest.pending) { _, pending in
            guard pending != nil else { return }
            admin.consumeRequest()
        }
        .task {
            store.startClock()
            NotificationsStore.shared.startListening()
            LiveActivityRegistrar.shared.start()
            WeddingPhotoStore.shared.resumeUploads()
            Task { await push.offerIfNeeded(isSample: WeddingContext.shared.isSample) }
            await content.refreshIfNeeded()
            await StayMigration.runIfNeeded(content: content)
        }
    }

    // MARK: Layouts

    /// iPhone (compact width): the screens under a floating glass bar, with Chat in its
    /// own round button beside it.
    private var barLayout: some View {
        ZStack(alignment: .bottom) {
            BrandPalette.background.ignoresSafeArea()

            screens

            if !isReadingThread {
                FloatingTabBar(selection: $selection, unreadCount: unreadChats)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

#if DEBUG && targetEnvironment(simulator)
            // Screenshot mode: the Siri / Spotlight composite for the captures.
            if ScreenshotFixture.target == "siri" {
                ScreenshotFixtureSiriScreen()
                    .transition(.opacity)
            }
#endif
        }
        .animation(.calm, value: isReadingThread)
        .overlay(alignment: .top) {
            ScreenChrome(showsCrest: selection == .home, onHost: { admin.requestEntry() },
                         showsMark: false, coverage: homeCoverage)
        }
    }

    /// iPhone Duo open (regular width): the system sidebar, like Mail and Notes, with
    /// its own button to collapse it.
    private var sidebarLayout: some View {
        NavigationSplitView(columnVisibility: $sidebarVisibility) {
            ShellSidebar(selection: $selection, unreadCount: unreadChats,
                         openSettings: { isShowingSettings = true }) {
                withAnimation(.calm) { sidebarVisibility = .detailOnly }
            }
            .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 320)
            // One button only: the system's own toggle is removed, and the app draws its
            // own in the sidebar's bar and, once collapsed, at the window's top left.
            .toolbar(removing: .sidebarToggle)
        } detail: {
            ZStack(alignment: .top) {
                BrandPalette.background.ignoresSafeArea()
                screens
            }
            .overlay(alignment: .top) {
                ScreenChrome(showsCrest: selection == .home, showsSwitcher: false,
                             onHost: { admin.requestEntry() },
                             showsMark: false, coverage: homeCoverage)
            }
            .toolbarBackground(.hidden, for: .navigationBar)
        }
        .navigationSplitViewStyle(.balanced)
        .fullScreenCover(isPresented: $isShowingSettings) {
            SettingsView()
        }
        .overlay(alignment: .topLeading) {
            // The screens hide the column's own bar, so the way back to a collapsed
            // sidebar is drawn here, where the system puts it. On the window rather
            // than the column, so it keeps clear of the sample-wedding banner.
            if sidebarVisibility == .detailOnly {
                SidebarRevealButton {
                    withAnimation(.calm) { sidebarVisibility = .all }
                }
                .padding(.leading, 16)
                .padding(.top, 6)
                // Fades in once the sidebar has slid away, never beside it.
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.35)),
                                        removal: .identity))
            }
        }
    }

    /// Every section stays alive at once, so each keeps its own state; only the
    /// selected one shows.
    private var screens: some View {
        ZStack {
            ForEach(AppTab.allCases) { tab in
                screen(for: tab)
                    .opacity(selection == tab ? 1 : 0)
                    .allowsHitTesting(selection == tab)
                    .accessibilityHidden(selection != tab)
            }
        }
        .onPreferenceChange(HomeCoverageKey.self) { homeCoverage = $0 }
        .animation(.softFade, value: selection)
        // Pinned to the window, so a screen that runs taller on a short wide window
        // (the folding iPhone's inner screen) can never push the chrome or the tab
        // bar outside the safe area. Top-aligned: an oversized screen may only
        // overflow downward (under the tab bar); centring it would shift every
        // header upward by half the overflow (the −30 pt header bug).
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
    }

    /// Conversations with something new, for Chat's badge.
    private var unreadChats: Int {
        chat.conversations.filter { chat.isUnread($0) }.count
    }

    /// A notification tap asked for a landing; it is only acted on once this root view
    /// is alive, so a tap that wakes the app waits for it to finish loading. Any open
    /// couple's area steps aside for it.
    private func openPendingLanding() {
        guard let landing = router.pending else { return }
        router.pending = nil
        admin.isAdminPresented = false

        switch landing {
        case .tab(let tab):
            router.isNotificationsPresented = false
            withAnimation(.calm) { selection = tab }
        case .announcementsComposer:
            router.isNotificationsPresented = false
            router.pendingAnnouncements = true
            withAnimation(.calm) { selection = .chat }
        case .notifications:
            // Already open? Then the tap simply keeps it where it is.
            router.isNotificationsPresented = true
        }
    }

    /// Keeps Spotlight in step with the open wedding.
    private func reindexSpotlight() {
        SpotlightIndexer.reindex(events: store.events, faqs: content.faqs, announcements: updates.records)
    }

    /// A conversation, or the admin's announcement composer, fills the screen to the
    /// bottom edge, so the bar steps aside.
    private var isReadingThread: Bool {
        selection == .chat && (chat.activeThreadID != nil || announcementDraft.isComposerOnScreen)
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .home:
            HomeView()
        case .schedule:
            ScheduleView(isActive: selection == .schedule)
        case .chat:
            ChatRootView(isActive: selection == .chat)
        case .story:
            StoryView()
        case .resort:
            ExperienceView(isActive: selection == .resort)
        case .settings:
            SettingsView(isTab: true)
        }
    }
}

// MARK: - Sidebar

/// Brings a collapsed sidebar back, in the system's sidebar symbol.
private struct SidebarRevealButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            BrandHaptics.tick()
            action()
        } label: {
            Image(systemName: "sidebar.left")
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(BrandPalette.ink)
                .frame(width: 44, height: 44)
                .background {
                    if #available(iOS 26.0, *) {
                        Circle().fill(Color.clear).glassEffect(.regular, in: .circle)
                    } else {
                        Circle().fill(.ultraThinMaterial)
                    }
                }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Show sidebar")
    }
}

/// The Duo's sidebar: the wedding switcher on top, the sections, and Settings set apart
/// at the bottom.
private struct ShellSidebar: View {
    @Binding var selection: AppTab
    let unreadCount: Int
    let openSettings: () -> Void
    let collapse: () -> Void

    var body: some View {
        List {
            Section {
                WeddingSwitcherCapsule(isOnPhoto: false)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 10, trailing: 4))
            }

            Section {
                ForEach(AppTab.sidebarTabs) { tab in
                    row(tab)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(BrandPalette.background.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Rectangle()
                    .fill(BrandPalette.hairline)
                    .frame(height: 1)
                    .padding(.horizontal, 20)
                row(.settings)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            .background(BrandPalette.background)
        }
        .navigationTitle("Milni")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    BrandHaptics.tick()
                    collapse()
                } label: {
                    Image(systemName: "sidebar.left")
                }
                .accessibilityLabel("Hide sidebar")
            }
        }
    }

    private func row(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            if tab == .settings {
                BrandHaptics.tick()
                openSettings()
                return
            }
            guard tab != selection else { return }
            BrandHaptics.tick()
            withAnimation(.calm) { selection = tab }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(isSelected ? BrandPalette.goldDeep : BrandPalette.body)
                    .frame(width: 26)
                Text(tab.title)
                    .brandFont(.bodyText)
                    .foregroundStyle(BrandPalette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if tab == .chat, unreadCount > 0 {
                    Text(unreadCount > 99 ? "99+" : "\(unreadCount)")
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(BrandPalette.ink)
                        .padding(.horizontal, 7)
                        .frame(minHeight: 22)
                        .background(Capsule().fill(BrandPalette.gold))
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(BrandPalette.gold.opacity(isSelected ? 0.16 : 0))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4))
        .accessibilityLabel(tab == .chat && unreadCount > 0 ? "Chat, \(unreadCount) unread" : tab.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// The app's root: the splash while the saved wedding loads, onboarding when there
/// is no wedding yet, otherwise the wedding itself. Switching weddings rebuilds the
/// wedding screens with a cross-fade into the new colours.
struct ContentView: View {
    private let context = WeddingContext.shared

    /// The look chosen in Settings, when the wedding's theme doesn't choose its own.
    @AppStorage(AppearancePreference.key) private var appearanceRaw = "system"
    @Environment(\.scenePhase) private var scenePhase
    private let phone = PhoneAppearance.shared

    var body: some View {
        ZStack {
            switch context.stage {
            case .launching:
                MilniSplashView()
                    .transition(.opacity)
            case .onboarding:
                OnboardingFlow()
                    .transition(.opacity)
            case .wedding:
                WeddingShell()
                    .id(context.shellKey)
                    .transition(.opacity)
            }

#if DEBUG && targetEnvironment(simulator)
            // Screenshot mode's ready/target markers ride above everything.
            ScreenshotFixtureMarkers()
#endif
        }
        .animation(.easeInOut(duration: 0.7), value: context.stage)
        .animation(.easeInOut(duration: 0.7), value: context.shellKey)
        // On the root, not on the wedding shell alone: covers and sheets presented
        // from here inherit the chosen look too.
        .preferredColorScheme(resolvedScheme)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { phone.refresh() } else if phase == .background { phone.pause() }
        }
        .overlay(alignment: .top) { AccountDeletionToast() }
        .fullScreenCover(item: Bindable(context).flowRequest) { request in
            OnboardingFlow(entry: request.entry) {
                context.closeFlow()
            }
        }
        .sheet(item: Bindable(context).pendingCohostInvite) { invite in
            CohostAcceptView(invite: invite)
        }
        .onOpenURL { url in
            if !context.handleCohostLink(url) { _ = context.handleJoinLink(url) }
        }
        .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
            guard let url = activity.webpageURL else { return }
            if !context.handleCohostLink(url) { _ = context.handleJoinLink(url) }
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let target = SpotlightIndexer.target(from: identifier) else { return }
            Task {
                // Let a cold launch finish loading the saved wedding first.
                for _ in 0..<50 where context.stage == .launching {
                    try? await Task.sleep(for: .milliseconds(100))
                }
                await SpotlightIndexer.open(target)
            }
        }
        .task {
            phone.refresh()
            ChatSession.shared.start()
            await context.bootstrap()
            ClipHandoff.openIfWaiting(in: context)
        }
    }

    /// A theme with its own look keeps it; otherwise Settings decides, falling back
    /// to the phone itself.
    private var resolvedScheme: ColorScheme? {
        if let scheme = context.colorScheme ?? AppearancePreference.scheme(for: appearanceRaw) {
            return scheme
        }
        // "Follow the phone" is passed on as the phone's actual look rather than nil:
        // SwiftUI leaves a forced dark (and a white status bar) behind when the choice
        // goes back to nil. Outside the wedding, screens keep choosing their own look.
        return context.stage == .wedding ? phone.scheme : nil
    }
}

#Preview {
    ContentView()
}
