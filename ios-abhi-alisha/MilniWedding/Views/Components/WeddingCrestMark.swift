import SwiftUI

/// The couple's mark at full size, in one colour: their uploaded crest or logo
/// (`monogram_url`), else A&A's bundled wreath, else the gold rings. Pass the theme
/// from `WeddingSnapshot.resolvedTheme`, which already applies that order.
struct WeddingCrestMark: View {
    let theme: WeddingTheme
    var color: Color = Milni.gold
    /// How long the rings take to draw when there is no crest.
    var ringsDuration: Double = 1.6
    var ringsDelay: Double = 0

    var hasCrest: Bool { theme.hasBundledCrest || theme.crestURL != nil }

    var body: some View {
        Group {
            if theme.hasBundledCrest {
                tinted(Image("crest"))
            } else if let url = theme.crestURL {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        tinted(image)
                    } else if phase.error != nil {
                        rings
                    } else {
                        Color.clear
                    }
                }
            } else {
                rings
            }
        }
        .accessibilityHidden(true)
    }

    private func tinted(_ image: Image) -> some View {
        image
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundStyle(color)
    }

    private var rings: some View {
        MilniRings(color: color, lineWidth: 0.9, duration: ringsDuration, showsOuter: false, breathes: false, delay: ringsDelay)
            .aspectRatio(1, contentMode: .fit)
    }
}
