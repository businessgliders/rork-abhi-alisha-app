import SwiftUI

// MARK: - Switcher capsule

/// Home's top-left capsule: the wedding's monogram and title. Opens the switcher.
struct WeddingSwitcherCapsule: View {
    /// Over Home's photograph (white on dark glass) or on a plain page such as the
    /// sidebar (ink on a matte card).
    var isOnPhoto = true

    private let context = WeddingContext.shared
    @State private var isPresented = false

    private var textColor: Color { isOnPhoto ? .white : BrandPalette.ink }

    var body: some View {
        Button {
            BrandHaptics.tick()
            isPresented = true
        } label: {
            HStack(spacing: 8) {
                SwitcherMark(snapshot: context.snapshot, size: 26,
                             ring: isOnPhoto ? Color(hex: 0xE6CF9A) : BrandPalette.gold,
                             ink: textColor, initialsColor: textColor)
                Text(context.snapshot.coupleNames)
                    .font(Milni.inter(13, weight: 600))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(textColor.opacity(0.85))
            }
            .padding(.leading, 5)
            .padding(.trailing, 12)
            .frame(height: 36)
            .background { glass }
            .contentShape(Capsule())
        }
        .buttonStyle(MilniPressStyle())
        .frame(minHeight: 44)
        .accessibilityLabel("\(context.snapshot.coupleNames). Switch wedding")
        .sheet(isPresented: $isPresented) {
            WeddingSwitcherSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

extension WeddingSwitcherCapsule {
    @ViewBuilder
    fileprivate var glass: some View {
        if !isOnPhoto {
            Capsule().fill(BrandPalette.card)
                .overlay(Capsule().stroke(BrandPalette.hairline, lineWidth: 1))
        } else if #available(iOS 26.0, *) {
            Capsule().fill(Color.clear)
                .glassEffect(.regular.tint(Color.black.opacity(0.18)), in: .capsule)
        } else {
            Capsule().fill(.ultraThinMaterial)
                .overlay(Capsule().fill(Color.black.opacity(0.2)))
        }
    }
}

// MARK: - Switcher sheet

struct WeddingSwitcherSheet: View {
    /// Shown as a Settings page: its own title, and actions that leave the page
    /// close Settings rather than just popping back.
    var pageTitle: String? = nil
    var closeSettings: (() -> Void)? = nil

    private let context = WeddingContext.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Rows already left on this phone, hidden before the server list catches up.
    @State private var gone: Set<String> = []
    @State private var leaving: WeddingSummary?
    @State private var busyID: String?
    @State private var share: HostSharePayload?
    @State private var detail: WeddingSummary?
    @State private var error: String?
    @State private var photoReports = PhotoReportStore.shared

    private var weddings: [WeddingSummary] {
        context.myWeddings.filter { !gone.contains($0.id.lowercased()) }
    }

    private var fade: Animation { reduceMotion ? .easeInOut(duration: 0.25) : .calm }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    if let pageTitle {
                        Text(pageTitle)
                            .brandFont(.eventTitle)
                            .foregroundStyle(BrandPalette.ink)
                            .accessibilityAddTraits(.isHeader)
                    } else {
                        Text("YOUR WEDDINGS")
                            .font(Milni.inter(11, weight: 600))
                            .tracking(2.4)
                            .foregroundStyle(BrandPalette.goldDeep)
                        Text("Switch wedding")
                            .font(Milni.cormorant(36))
                            .foregroundStyle(BrandPalette.ink)
                    }
                    if let error {
                        Text(error)
                            .font(Milni.inter(13))
                            .foregroundStyle(BrandPalette.overdue)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                            .transition(.opacity)
                    }
                }
                .padding(.top, pageTitle == nil ? 28 : 4)
                .padding(.bottom, 12)
                .plainRow()

                if context.isSample {
                    row(
                        mark: context.snapshot,
                        title: context.snapshot.coupleNames,
                        detail: "Sample wedding",
                        badge: nil,
                        selected: true
                    ) {}
                    .plainRow()
                }
                ForEach(weddings) { wedding in
                    row(
                        mark: wedding.id.lowercased() == context.weddingID.lowercased() ? context.snapshot : wedding.snapshot,
                        title: wedding.title,
                        detail: wedding.dateRange ?? "Dates to come",
                        badge: badge(for: wedding),
                        selected: !context.isSample && wedding.id.lowercased() == context.weddingID.lowercased(),
                        isBusy: busyID == wedding.id
                    ) {
                        BrandHaptics.soft()
                        // Tapping a wedding opens what it can do, with Switch up top.
                        detail = wedding
                    }
                    .plainRow()
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        trailingActions(wedding)
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        leadingActions(wedding)
                    }
                }
                if weddings.isEmpty, !context.isSample {
                    row(
                        mark: context.snapshot,
                        title: context.snapshot.coupleNames,
                        detail: context.snapshot.placeLine ?? "",
                        badge: nil,
                        selected: true
                    ) {}
                    .plainRow()
                }

                if !weddings.isEmpty {
                    Text("Swipe a wedding for more")
                        .font(Milni.inter(12))
                        .foregroundStyle(BrandPalette.body.opacity(0.75))
                        .padding(.top, 10)
                        .plainRow()
                }

                VStack(spacing: 10) {
                    Button {
                        open(.joinCode)
                    } label: {
                        Label("Join another wedding", systemImage: "envelope.open")
                    }
                    .buttonStyle(MilniButtonStyle(kind: .primary, ink: BrandPalette.ink, paper: BrandPalette.background))

                    Button {
                        open(.create)
                    } label: {
                        Label("Create a wedding", systemImage: "plus")
                    }
                    .buttonStyle(MilniButtonStyle(kind: .secondary, ink: BrandPalette.ink, paper: BrandPalette.background))
                }
                .padding(.top, 22)
                .plainRow()

                // The host's area, without a swipe needed.
                if let current = currentWedding, canManageCurrent {
                    Button {
                        openCoupleArea(current, route: nil)
                    } label: {
                        HStack(spacing: 8) {
                            Label("Manage this wedding", systemImage: "key.horizontal")
                                .font(Milni.inter(14, weight: 500))
                                .foregroundStyle(BrandPalette.goldDeep)
                            if photoReports.openCount > 0 {
                                OpenReportsBadge(count: photoReports.openCount)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                    .plainRow()
                    .task { await photoReports.refresh() }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollIndicators(.hidden)
        .background(BrandPalette.background.ignoresSafeArea())
        .animation(fade, value: weddings.map(\.id))
        .animation(fade, value: error)
        .task { await context.refreshMyWeddings() }
        .sheet(item: $share) { payload in
            HostShareSheet(items: payload.items)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $detail) { wedding in
            WeddingDetailSheet(
                wedding: wedding,
                isSelected: !context.isSample && wedding.id.lowercased() == context.weddingID.lowercased(),
                isHost: isHost(wedding),
                isCohost: isCohost(wedding),
                isPending: isPending(wedding),
                onSwitch: {
                    detail = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        context.switchTo(wedding)
                    }
                },
                onLeave: {
                    detail = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        leaving = wedding
                    }
                },
                onManage: {
                    detail = nil
                    openCoupleArea(wedding, route: nil)
                }
            )
            .presentationDetents([.medium, .large])
        }
        .alert(
            leaveTitle,
            isPresented: Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } })
        ) {
            Button(isPending(leaving) ? "Cancel request" : "Leave", role: .destructive) {
                if let wedding = leaving { Task { await leave(wedding) } }
            }
            Button(isPending(leaving) ? "Keep request" : "Stay", role: .cancel) { leaving = nil }
        } message: {
            Text(isPending(leaving)
                 ? "The couple won't see your request any more. You can ask again with the code."
                 : "You'll need the code to rejoin.")
        }
    }

    // MARK: Roles

    private func isHost(_ wedding: WeddingSummary) -> Bool { wedding.role?.lowercased() == "host" }
    private func isCohost(_ wedding: WeddingSummary) -> Bool { wedding.roleBadge == "Co-host" }
    private func isPending(_ wedding: WeddingSummary?) -> Bool { wedding?.status?.lowercased() == "pending" }

    private var currentWedding: WeddingSummary? {
        guard !context.isSample else { return nil }
        return context.myWeddings.first { $0.id.lowercased() == context.weddingID.lowercased() }
    }

    private var canManageCurrent: Bool {
        guard let wedding = currentWedding else { return false }
        return (isHost(wedding) || isCohost(wedding)) && !isPending(wedding)
    }

    private func badge(for wedding: WeddingSummary) -> RowBadge {
        if isPending(wedding) { return RowBadge(text: "Pending", muted: true) }
        if isHost(wedding) { return RowBadge(text: "Host", muted: false) }
        if isCohost(wedding) { return RowBadge(text: "Co-host", muted: false) }
        return RowBadge(text: "Guest", muted: true)
    }

    private var leaveTitle: String {
        guard let wedding = leaving else { return "" }
        return isPending(wedding)
            ? "Cancel your request to join \(wedding.coupleNames)?"
            : "Leave \(wedding.coupleNames)?"
    }

    // MARK: Swipe actions

    @ViewBuilder
    private func trailingActions(_ wedding: WeddingSummary) -> some View {
        if isHost(wedding) && !isPending(wedding) {
            Button {
                openCoupleArea(wedding, route: .guests)
            } label: {
                Label("Manage", systemImage: "person.2")
            }
            .tint(BrandPalette.goldDeep)
        } else {
            Button {
                BrandHaptics.tick()
                leaving = wedding
            } label: {
                if isPending(wedding) {
                    Label("Cancel request", systemImage: "xmark")
                } else {
                    Label("Leave", systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
            .tint(.red)
        }
    }

    @ViewBuilder
    private func leadingActions(_ wedding: WeddingSummary) -> some View {
        if !isPending(wedding) {
            if isHost(wedding) || isCohost(wedding) {
                Button {
                    openCoupleArea(wedding, route: nil)
                } label: {
                    Label("Couple's area", systemImage: "key.horizontal")
                }
                .tint(BrandPalette.goldDeep)
            } else {
                Button {
                    Task { await shareInvite(wedding) }
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                .tint(BrandPalette.gold)
            }
        }
    }

    // MARK: Actions

    private func close() {
        if let closeSettings { closeSettings() } else { dismiss() }
    }

    private func open(_ entry: WeddingContext.OnboardingEntry) {
        BrandHaptics.tick()
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            context.presentFlow(entry)
        }
    }

    /// Switches to the wedding if needed, then opens its couple's area.
    private func openCoupleArea(_ wedding: WeddingSummary, route: CoupleRoute?) {
        BrandHaptics.soft()
        let isCurrent = !context.isSample && wedding.id.lowercased() == context.weddingID.lowercased()
        close()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            if !isCurrent { context.switchTo(wedding) }
            DispatchQueue.main.asyncAfter(deadline: .now() + (isCurrent ? 0 : 0.7)) {
                AdminSession.request.open(route)
            }
        }
    }

    private func leave(_ wedding: WeddingSummary) async {
        leaving = nil
        busyID = wedding.id
        defer { busyID = nil }
        let wasCurrent = !context.isSample && wedding.id.lowercased() == context.weddingID.lowercased()
        do {
            try await HostAPI.shared.leaveWedding(weddingID: wedding.id)
            BrandHaptics.tick()
            withAnimation(fade) {
                _ = gone.insert(wedding.id.lowercased())
                error = nil
            }
            if wasCurrent {
                close()
                try? await Task.sleep(for: .milliseconds(350))
                await context.didLeaveCurrentWedding()
            } else {
                await context.refreshMyWeddings()
            }
        } catch {
            withAnimation(fade) {
                self.error = isPending(wedding)
                    ? "We couldn't cancel your request. Check your connection and try again."
                    : "We couldn't take you out of this wedding. Check your connection and try again."
            }
        }
    }

    private func shareInvite(_ wedding: WeddingSummary) async {
        BrandHaptics.tick()
        busyID = wedding.id
        defer { busyID = nil }
        let code = try? await HostAPI.shared.joinCode(weddingID: wedding.id)
        if let code, !code.isEmpty {
            share = HostSharePayload(items: [
                "Join \(wedding.coupleNames)'s wedding on Milni: https://milniapp.com/j/\(code)"
            ])
        } else {
            withAnimation(fade) { error = "The invitation link isn't available right now. Ask the couple for their code." }
        }
    }

    // MARK: Row

    struct RowBadge {
        let text: String
        let muted: Bool
    }

    private func row(
        mark: WeddingSnapshot,
        title: String,
        detail: String,
        badge: RowBadge?,
        selected: Bool,
        isBusy: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                SwitcherMark(snapshot: mark, size: 44, ring: BrandPalette.gold, ink: BrandPalette.goldDeep, initialsColor: BrandPalette.ink)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(Milni.cormorant(22, weight: 500))
                            .foregroundStyle(BrandPalette.ink)
                            .lineLimit(1)
                        if let badge {
                            Text(badge.text.uppercased())
                                .font(Milni.inter(9, weight: 600))
                                .tracking(1.4)
                                .foregroundStyle(badge.muted ? BrandPalette.body : BrandPalette.goldDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(badge.muted ? BrandPalette.hairline.opacity(0.6) : Color.clear))
                                .overlay(Capsule().strokeBorder(
                                    badge.muted ? Color.clear : BrandPalette.gold.opacity(0.6),
                                    lineWidth: 0.8
                                ))
                                .fixedSize()
                        }
                    }
                    if !detail.isEmpty {
                        Text(detail)
                            .font(Milni.inter(13))
                            .foregroundStyle(BrandPalette.body)
                    }
                }
                Spacer(minLength: 8)
                if isBusy {
                    ProgressView()
                } else if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(BrandPalette.goldDeep)
                }
            }
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(BrandPalette.hairline).frame(height: 0.5)
            }
        }
        .buttonStyle(MilniPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension View {
    /// A List row that looks like the sheet's own paper, edge to edge.
    func plainRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: 0, leading: 24, bottom: 0, trailing: 24))
            .listRowBackground(BrandPalette.background)
            .listRowSeparator(.hidden)
    }
}

// MARK: - Sample mode

/// A thin line across the top while browsing the sample wedding.
struct SampleWeddingBanner: View {
    var body: some View {
        Button {
            BrandHaptics.tick()
            WeddingContext.shared.goToOnboarding(.choose)
        } label: {
            HStack(spacing: 6) {
                Text("Sample wedding")
                    .foregroundStyle(Milni.champagneLight)
                Text("·").foregroundStyle(Milni.champagneLight.opacity(0.6))
                Text("Join yours")
                    .foregroundStyle(Color(hex: 0xF4EBDC))
                    .underline()
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF4EBDC))
            }
            .font(Milni.inter(12, weight: 500))
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(Milni.midnight)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("You're browsing a sample wedding. Join yours.")
    }
}

/// Shown in place of Chat and My Outfits while browsing the sample.
struct SampleJoinCard: View {
    var symbol = "bubble.left.and.bubble.right"

    var body: some View {
        VStack(spacing: 18) {
            MilniRings(color: BrandPalette.gold, lineWidth: 1, duration: 1.6, showsOuter: false, breathes: false)
                .frame(width: 64, height: 64)
            Text("Join a wedding to chat and plan outfits")
                .font(Milni.cormorant(32))
                .foregroundStyle(BrandPalette.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("The sample shows how a wedding week looks. Conversations and outfits are for the guests of each wedding.")
                .font(Milni.inter(15))
                .lineSpacing(4)
                .foregroundStyle(BrandPalette.body)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Join a wedding") {
                BrandHaptics.tick()
                WeddingContext.shared.goToOnboarding(.choose)
            }
            .buttonStyle(MilniButtonStyle(kind: .primary, ink: BrandPalette.ink, paper: BrandPalette.background))
            .padding(.top, 8)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(BrandPalette.background.ignoresSafeArea())
    }
}

// MARK: - Empty schedule

/// Before the couple adds events: their monogram and a quiet line.
struct WeddingEmptyState: View {
    var title = "Your schedule will appear here"
    var message = "Each ceremony, with its time, place and dress code, shows up as soon as it's added."

    var body: some View {
        VStack(spacing: 16) {
            MilniMonogram(initials: ActiveWedding.snapshot.initials, size: 72, ring: BrandPalette.gold, textColor: BrandPalette.ink)
            Text(title)
                .font(Milni.cormorant(28))
                .foregroundStyle(BrandPalette.ink)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Milni.inter(14))
                .lineSpacing(4)
                .foregroundStyle(BrandPalette.body)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Wedding detail sheet

/// What one wedding in the switcher can do, opened by tapping its row: switch to it,
/// and — unless the person is the host — leave it. A host hands over or deletes the
/// wedding from the Couple's area instead, so leaving is never offered to them.
private struct WeddingDetailSheet: View {
    let wedding: WeddingSummary
    let isSelected: Bool
    let isHost: Bool
    let isCohost: Bool
    let isPending: Bool
    let onSwitch: () -> Void
    let onLeave: () -> Void
    let onManage: () -> Void

    @State private var isMuted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(BrandPalette.hairline)
                .frame(width: 34, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            HStack(spacing: 14) {
                SwitcherMark(snapshot: isSelected ? WeddingContext.shared.snapshot : wedding.snapshot, size: 52, ring: BrandPalette.gold, ink: BrandPalette.goldDeep, initialsColor: BrandPalette.ink)
                VStack(alignment: .leading, spacing: 4) {
                    Text(wedding.title)
                        .font(Milni.cormorant(28, weight: 500))
                        .foregroundStyle(BrandPalette.ink)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(wedding.dateRange ?? "Dates to come")
                        .font(Milni.inter(13))
                        .foregroundStyle(BrandPalette.body)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)

            if isPending {
                Text("Waiting for the couple to approve your request.")
                    .font(Milni.inter(13))
                    .foregroundStyle(BrandPalette.body)
                    .padding(.horizontal, 24)
                    .padding(.top, 10)
            }

            VStack(spacing: 10) {
                if !isSelected {
                    Button {
                        BrandHaptics.soft()
                        onSwitch()
                    } label: {
                        Label("Switch", systemImage: "arrow.left.arrow.right")
                    }
                    .buttonStyle(MilniButtonStyle(kind: .primary, ink: BrandPalette.ink, paper: BrandPalette.background))
                }

                if isHost && !isPending {
                    Button {
                        BrandHaptics.soft()
                        onManage()
                    } label: {
                        Label("Hand over or delete in the Couple's area", systemImage: "key.horizontal")
                    }
                    .buttonStyle(MilniButtonStyle(kind: .secondary, ink: BrandPalette.ink, paper: BrandPalette.background))
                } else {
                    Button {
                        BrandHaptics.tick()
                        onLeave()
                    } label: {
                        Label(isPending ? "Cancel your request" : "Leave this wedding", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(MilniButtonStyle(kind: .secondary, ink: BrandPalette.overdue, paper: BrandPalette.background))
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)

            if !isPending {
                Toggle(isOn: $isMuted) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mute")
                            .font(Milni.inter(15, weight: 500))
                            .foregroundStyle(BrandPalette.ink)
                        Text("No banners from this wedding while Milni is open.")
                            .font(Milni.inter(13))
                            .foregroundStyle(BrandPalette.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(BrandPalette.goldDeep)
                .frame(minHeight: 54)
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .onAppear { isMuted = WeddingMute.isMuted(wedding.id) }
                .onChange(of: isMuted) { _, muted in WeddingMute.setMuted(wedding.id, muted) }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(BrandPalette.background.ignoresSafeArea())
        .presentationDragIndicator(.hidden)
        .accessibilityElement(children: .contain)
    }
}

/// A wedding's small round mark in the switcher: the couple's crest inside a fine gold
/// ring, or their initials when the wedding has no crest.
private struct SwitcherMark: View {
    let snapshot: WeddingSnapshot
    let size: CGFloat
    let ring: Color
    let ink: Color
    let initialsColor: Color

    var body: some View {
        let theme = snapshot.resolvedTheme
        if theme.hasBundledCrest || theme.crestURL != nil {
            WeddingCrestMark(theme: theme, color: ink)
                .padding(size * 0.16)
                .frame(width: size, height: size)
                .overlay(Circle().strokeBorder(ring, lineWidth: 0.8))
        } else {
            MilniMonogram(initials: snapshot.initials, size: size, ring: ring, textColor: initialsColor)
        }
    }
}
