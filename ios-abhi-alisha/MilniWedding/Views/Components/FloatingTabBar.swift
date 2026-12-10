import SwiftUI

/// The sections of the app. The "story" tab is titled Gallery (with Our Family and
/// Our Story inside); "resort" is My Experience ("My Week" on the iPhone bar). Chat is
/// not on the bar: it has its own round button beside it. Raw values stay for deep links.
enum AppTab: String, CaseIterable, Hashable, Identifiable {
    case home
    case schedule
    case chat
    case story
    case resort
    case settings

    var id: String { rawValue }

    /// The four tabs on the iPhone bar, in order. Chat sits apart, in its own button;
    /// Settings opens from the My Week header.
    static let barTabs: [AppTab] = [.home, .schedule, .story, .resort]

    /// The sidebar's main sections; Settings sits apart at the bottom.
    static let sidebarTabs: [AppTab] = [.home, .schedule, .chat, .story, .resort]

    var title: String {
        switch self {
        case .home: return "Home"
        case .schedule: return "Schedule"
        case .chat: return "Chat"
        case .story: return "Gallery"
        case .resort: return "My Week"
        case .settings: return "Settings"
        }
    }

    /// The shorter name the narrow iPhone bar uses.
    var barTitle: String { title }

    /// Outline-only SF Symbols — the fill variants are never used.
    var symbolName: String {
        switch self {
        case .home: return "house"
        case .schedule: return "sparkles"
        case .chat: return "bubble.left.and.bubble.right"
        case .story: return "photo.on.rectangle"
        case .resort: return "sparkle"
        case .settings: return "gearshape"
        }
    }
}

/// A floating Liquid Glass pill, inset from every edge, that content scrolls beneath,
/// with Chat in its own round button to the right (like Search in Apple's own apps).
/// The bar and the button are the only glass in the app; cards stay matte.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    /// Conversations with something new, for the Chat button's badge.
    var unreadCount: Int = 0

    /// Height of the pill itself (and the diameter of the Chat button).
    static let barHeight: CGFloat = 58
    /// Inset from the screen edges and the bottom safe area.
    static let edgeInset: CGFloat = 13
    /// Space between the pill and the Chat button.
    static let chatGap: CGFloat = 10
    /// Space scrolling content must reserve so the last element clears the bar:
    /// the bar plus 24 pt.
    static let contentReserve: CGFloat = barHeight + edgeInset + 24

    var body: some View {
        HStack(spacing: Self.chatGap) {
            pill
            ChatOrb(isSelected: selection == .chat, unreadCount: unreadCount) {
                select(.chat)
            }
        }
        .padding(.horizontal, Self.edgeInset)
        .padding(.bottom, Self.edgeInset)
    }

    private var pill: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.barTabs) { tab in
                Button {
                    select(tab)
                } label: {
                    item(for: tab)
                }
                .buttonStyle(TabItemStyle())
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(tab == selection ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.horizontal, 4)
        .frame(height: Self.barHeight)
        .background(GlassSurface())
        .overlay(GlassRim())
        .overlay(GlassGloss())
        .clipShape(Capsule(style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 22, x: 0, y: 10)
        .shadow(color: Color.black.opacity(0.06), radius: 3, x: 0, y: 1)
    }

    // MARK: - Items

    private func item(for tab: AppTab) -> some View {
        let isSelected = tab == selection

        return VStack(spacing: 5) {
            Image(systemName: tab.symbolName)
                .symbolVariant(.none)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 20, weight: isSelected ? .regular : .light))
                .foregroundStyle(isSelected ? BrandPalette.goldDeep : BrandPalette.tabInactive)
                .frame(height: 22)
                .shadow(
                    color: isSelected ? BrandPalette.gold.opacity(0.35) : .clear,
                    radius: isSelected ? 7 : 0
                )

            Text(tab.barTitle.uppercased())
                .font(BrandLabel.font(size: 8.5, weight: isSelected ? .semibold : .medium))
                .tracking(0.9)
                .foregroundStyle(isSelected ? BrandPalette.goldDeep : BrandPalette.tabInactive)
                .lineLimit(1)
                .minimumScaleFactor(0.68)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.barHeight - 8)
        .background {
            // The selected tab sits on a soft gold-tinted capsule.
            Capsule(style: .continuous)
                .fill(BrandPalette.gold.opacity(isSelected ? 0.16 : 0))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(BrandPalette.gold.opacity(isSelected ? 0.28 : 0), lineWidth: 0.75)
                )
        }
        .frame(height: Self.barHeight)
        .contentShape(Rectangle())
        .animation(.calm, value: isSelected)
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        BrandHaptics.tick()
        withAnimation(.calm) {
            selection = tab
        }
    }

}

// MARK: - Edge rail (iPhone Duo open)

/// The open iPhone Duo's navigation: a slim glass rail standing on the trailing edge,
/// icons only, with Chat and Settings in it. It replaces the sidebar, so every screen
/// keeps the full width of the inner display.
struct EdgeTabRail: View {
    @Binding var selection: AppTab
    var unreadCount: Int = 0
    let openSettings: () -> Void

    /// Width of the rail itself.
    static let width: CGFloat = 64
    /// Inset from the trailing and bottom edges.
    static let edgeInset: CGFloat = 14
    /// Space screens leave clear on the trailing side.
    static let contentReserve: CGFloat = width + edgeInset + 10

    private static let tabs: [AppTab] = [.home, .schedule, .chat, .story, .resort]

    var body: some View {
        VStack(spacing: 6) {
            ForEach(Self.tabs) { tab in
                Button { select(tab) } label: { item(for: tab) }
                    .buttonStyle(TabItemStyle())
                    .accessibilityLabel(tab == .chat && unreadCount > 0 ? "Chat, \(unreadCount) unread" : tab.title)
                    .accessibilityAddTraits(tab == selection ? [.isButton, .isSelected] : .isButton)
            }

            Capsule()
                .fill(BrandPalette.gold.opacity(0.25))
                .frame(width: 22, height: 1)
                .padding(.vertical, 4)

            Button {
                BrandHaptics.tick()
                openSettings()
            } label: {
                icon("gearshape", isSelected: false)
            }
            .buttonStyle(TabItemStyle())
            .accessibilityLabel("Settings")
        }
        .padding(.vertical, 8)
        .frame(width: Self.width)
        .background(GlassSurface())
        .overlay(GlassRim())
        .overlay(GlassGloss())
        .clipShape(Capsule(style: .continuous))
        .shadow(color: Color.black.opacity(0.16), radius: 22, x: 0, y: 10)
        .shadow(color: Color.black.opacity(0.06), radius: 3, x: 0, y: 1)
        .padding(.trailing, Self.edgeInset)
        .padding(.bottom, Self.edgeInset)
    }

    private func item(for tab: AppTab) -> some View {
        icon(tab.symbolName, isSelected: tab == selection)
            .overlay(alignment: .topTrailing) {
                if tab == .chat, unreadCount > 0 {
                    Text(unreadCount > 9 ? "9+" : "\(unreadCount)")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(BrandPalette.ink)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 18, minHeight: 18)
                        .background(Capsule().fill(BrandPalette.gold))
                        .overlay(Capsule().stroke(BrandPalette.background, lineWidth: 1.5))
                        .offset(x: 2, y: -1)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.calm, value: unreadCount)
    }

    private func icon(_ symbol: String, isSelected: Bool) -> some View {
        Image(systemName: symbol)
            .symbolVariant(.none)
            .symbolRenderingMode(.monochrome)
            .font(.system(size: 20, weight: isSelected ? .regular : .light))
            .foregroundStyle(isSelected ? BrandPalette.goldDeep : BrandPalette.tabInactive)
            .frame(width: 50, height: 50)
            .background {
                Circle()
                    .fill(BrandPalette.gold.opacity(isSelected ? 0.16 : 0))
                    .overlay(Circle().strokeBorder(BrandPalette.gold.opacity(isSelected ? 0.28 : 0), lineWidth: 0.75))
            }
            .contentShape(Circle())
            .animation(.calm, value: isSelected)
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        BrandHaptics.tick()
        withAnimation(.calm) { selection = tab }
    }
}

// MARK: - Chat button

/// Chat's own round button beside the bar: ink, with the chat symbol and a gold badge
/// for unread conversations. Lit gold while Chat is open.
private struct ChatOrb: View {
    let isSelected: Bool
    let unreadCount: Int
    let action: () -> Void

    private var size: CGFloat { FloatingTabBar.barHeight }

    var body: some View {
        Button(action: action) {
            Image(systemName: AppTab.chat.symbolName)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(isSelected ? BrandPalette.ink : BrandPalette.background)
                .frame(width: size, height: size)
                .background {
                    Circle().fill(isSelected ? BrandPalette.gold : BrandPalette.ink)
                }
                .overlay {
                    Circle().strokeBorder(
                        isSelected ? BrandPalette.goldDeep.opacity(0.6) : BrandPalette.gold.opacity(0.35),
                        lineWidth: 1
                    )
                }
                .overlay(alignment: .topTrailing) {
                    if unreadCount > 0 {
                        Text(unreadCount > 9 ? "9+" : "\(unreadCount)")
                            .font(.system(size: 11, weight: .bold).monospacedDigit())
                            .foregroundStyle(BrandPalette.ink)
                            .padding(.horizontal, 5)
                            .frame(minWidth: 20, minHeight: 20)
                            .background(Capsule().fill(BrandPalette.gold))
                            .overlay(Capsule().stroke(BrandPalette.background, lineWidth: 2))
                            .offset(x: 3, y: -3)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .contentShape(Circle())
                .animation(.calm, value: isSelected)
                .animation(.calm, value: unreadCount)
        }
        .buttonStyle(TabItemStyle())
        .shadow(color: Color.black.opacity(0.2), radius: 18, x: 0, y: 8)
        .accessibilityLabel(unreadCount > 0 ? "Chat, \(unreadCount) unread" : "Chat")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Glass

private struct GlassSurface: View {
    var body: some View {
        if #available(iOS 26.0, *) {
            Capsule(style: .continuous)
                .fill(Color.clear)
                .glassEffect(.regular, in: .capsule)
        } else {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule(style: .continuous)
                        .fill(BrandPalette.card.opacity(0.22))
                )
        }
    }
}

/// Hairline rim that catches light along the top edge.
private struct GlassRim: View {
    var body: some View {
        Capsule(style: .continuous)
            .strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.55),
                        Color.white.opacity(0.12),
                        BrandPalette.gold.opacity(0.22)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
            .allowsHitTesting(false)
    }
}

/// A soft inner gloss so the pill reads as glass rather than a flat blur.
private struct GlassGloss: View {
    var body: some View {
        Capsule(style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.22), Color.white.opacity(0)],
                    startPoint: .top,
                    endPoint: .center
                )
            )
            .padding(1)
            .blendMode(.plusLighter)
            .allowsHitTesting(false)
    }
}

/// Barely-there press feedback for the glass bar.
private struct TabItemStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.18), value: configuration.isPressed)
    }
}
