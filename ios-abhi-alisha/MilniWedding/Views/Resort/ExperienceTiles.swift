import SwiftUI

// MARK: - Feature tiles

/// The guest's week, sized by weight: My Outfits as the large signature card, Questions
/// as a full-width row, and Packing list and A toast as two small tiles. Each icon
/// carries a slow, gentle loop that stops the moment Reduce Motion is on.
struct ExperienceTiles: View {
    var onOutfits: () -> Void
    var onQuestions: () -> Void
    var onPacking: () -> Void
    var onToast: () -> Void

    @Environment(ContentStore.self) private var content
    @Environment(ScheduleStore.self) private var schedule
    @State private var outfits = OutfitStore.shared

    var body: some View {
        VStack(spacing: 12) {
            OutfitsFeatureCard(filled: outfitProgress.filled, total: outfitProgress.total, action: onOutfits)

            QuestionsWeekRow(
                title: "Questions",
                subtitle: questionsSubtitle,
                icon: { TileIcon(kind: .questions) },
                action: onQuestions
            )

            HStack(alignment: .top, spacing: 12) {
                SmallExperienceTile(
                    title: "Packing list",
                    subtitle: "From your events and the forecast",
                    icon: { TileIcon(kind: .packing, size: 36) },
                    action: onPacking
                )
                SmallExperienceTile(
                    title: "A toast",
                    subtitle: "Drafted privately",
                    icon: { TileIcon(kind: .toast, size: 36) },
                    action: onToast
                )
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .task {
            outfits.syncUser()
        }
    }

    private var outfitProgress: (filled: Int, total: Int) {
        let events = schedule.events.filter { $0.isActive != false && !$0.isFarewell }
        let total = events.count * OutfitCategory.allCases.count
        let filled = events.reduce(0) { $0 + outfits.filledSlots(for: $1.id) }
        return (filled, total)
    }

    private var questionsSubtitle: String {
        let count = content.faqs.count
        return count == 0
            ? "Travel, payments and more"
            : "\(count) answers, all searchable"
    }
}

/// My Outfits, the signature feature: a large card with a badge, what it is for,
/// progress, and three short chips naming what it does.
private struct OutfitsFeatureCard: View {
    let filled: Int
    let total: Int
    let action: () -> Void

    private var fraction: Double { total > 0 ? min(Double(filled) / Double(total), 1) : 0 }

    var body: some View {
        Button {
            BrandHaptics.soft()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    TileIcon(kind: .outfits, size: 54)
                    Spacer(minLength: 8)
                    Text("Signature")
                        .font(BrandLabel.font(size: 10, weight: .semibold))
                        .tracking(1.6)
                        .textCase(.uppercase)
                        .foregroundStyle(BrandPalette.background)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(BrandPalette.goldDeep))
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("My Outfits")
                        .brandFont(.eventTitle)
                        .foregroundStyle(BrandPalette.ink)
                    Text("Plan a look for every event, so nothing is a surprise on the day.")
                        .brandFont(.bodySmall)
                        .foregroundStyle(BrandPalette.body)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if total > 0 {
                    HStack(spacing: 10) {
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(BrandPalette.hairline)
                                Capsule()
                                    .fill(BrandPalette.gold)
                                    .frame(width: max(proxy.size.width * fraction, filled > 0 ? 6 : 0))
                            }
                        }
                        .frame(height: 6)
                        Text(filled == 0 ? "Not started" : "\(filled) of \(total) planned")
                            .font(BrandLabel.font(size: 11.5, weight: .semibold))
                            .foregroundStyle(BrandPalette.goldDeep)
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(filled == 0 ? "Not started" : "\(filled) of \(total) pieces planned")
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { chips }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            FeatureChip(text: "Dress codes per event")
                            FeatureChip(text: "Photos of your looks")
                        }
                        FeatureChip(text: "Private to you")
                    }
                    VStack(alignment: .leading, spacing: 6) { chips }
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(BrandPalette.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(BrandPalette.gold.opacity(0.45), lineWidth: 1)
            )
            .shadow(color: BrandPalette.gold.opacity(0.18), radius: 18, x: 0, y: 10)
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Plan your look for each event")
    }

    @ViewBuilder
    private var chips: some View {
        FeatureChip(text: "Dress codes per event")
        FeatureChip(text: "Photos of your looks")
        FeatureChip(text: "Private to you")
    }
}

private struct FeatureChip: View {
    let text: String

    var body: some View {
        Text(text)
            .font(BrandLabel.font(size: 11, weight: .medium))
            .foregroundStyle(BrandPalette.goldDeep)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(BrandPalette.gold.opacity(0.12)))
            .overlay(Capsule().stroke(BrandPalette.gold.opacity(0.3), lineWidth: 1))
    }
}

/// A medium feature: one full-width row with an icon, title, line and chevron.
private struct QuestionsWeekRow<Icon: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void

    var body: some View {
        Button {
            BrandHaptics.soft()
            action()
        } label: {
            MatteCard(cornerRadius: 20) {
                HStack(spacing: 14) {
                    icon()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .brandFont(.bodyText)
                            .foregroundStyle(BrandPalette.ink)
                        Text(subtitle)
                            .brandFont(.bodySmall)
                            .foregroundStyle(BrandPalette.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(BrandPalette.goldDeep)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 70, alignment: .leading)
            }
        }
        .buttonStyle(PressableStyle())
    }
}

/// A small feature: half width, a smaller icon and a short line.
private struct SmallExperienceTile<Icon: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let icon: () -> Icon
    let action: () -> Void

    var body: some View {
        Button {
            BrandHaptics.soft()
            action()
        } label: {
            MatteCard(cornerRadius: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    icon()
                    VStack(alignment: .leading, spacing: 2) {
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
                .padding(14)
                .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: .topLeading)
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
    var size: CGFloat = 46

    @State private var moving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle()
                .fill(BrandPalette.gold.opacity(0.1))
            icon
        }
        .frame(width: size, height: size)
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
