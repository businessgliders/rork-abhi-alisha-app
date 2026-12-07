import SwiftUI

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
