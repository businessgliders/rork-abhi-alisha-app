import SwiftUI

/// A soft gold halo that breathes behind the Schedule card, so the card stands forward
/// of the string of lights. Under Reduce Motion it holds still at a gentle glow.
struct CardHalo: View {
    var cornerRadius: CGFloat = 26

    @State private var bright = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius + 6, style: .continuous)
            .fill(
                RadialGradient(
                    colors: [BrandPalette.gold.opacity(0.7), BrandPalette.gold.opacity(0.35)],
                    center: .center,
                    startRadius: 20,
                    endRadius: 320
                )
            )
            .padding(-12)
            .blur(radius: bright ? 34 : 24)
            .opacity(bright ? 0.95 : 0.55)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { bright = true; return }
                withAnimation(.easeInOut(duration: 3.4).repeatForever(autoreverses: true)) {
                    bright = true
                }
            }
    }
}

/// A fine gold rim around the card with a slow glint that travels the edge, like light
/// catching gilt. The glint is skipped under Reduce Motion; the rim stays.
struct GildedRim: View {
    var cornerRadius: CGFloat = 26

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    var body: some View {
        ZStack {
            shape.strokeBorder(
                LinearGradient(
                    colors: [BrandPalette.goldPale, BrandPalette.gold, BrandPalette.goldDeep.opacity(0.8)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.1
            )

            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                    let seconds = context.date.timeIntervalSinceReferenceDate
                    let angle = (seconds.truncatingRemainder(dividingBy: 9) / 9) * 360
                    shape.strokeBorder(
                        AngularGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .clear, location: 0.40),
                                .init(color: Color.white.opacity(0.95), location: 0.5),
                                .init(color: BrandPalette.gold.opacity(0.9), location: 0.54),
                                .init(color: .clear, location: 0.64),
                                .init(color: .clear, location: 1)
                            ],
                            center: .center,
                            angle: .degrees(angle)
                        ),
                        lineWidth: 2
                    )
                    .blur(radius: 0.6)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
