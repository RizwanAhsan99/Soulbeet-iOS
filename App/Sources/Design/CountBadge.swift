import SwiftUI

/// Nothing for none, and never wider than two signs.
func countText(_ count: Int) -> String? { count <= 0 ? nil : count > 9 ? "9+" : "\(count)" }

/// The number at the corner of a button.
struct CountBadge: View {
    let count: Int

    var body: some View {
        if let text = countText(count) {
            Text(text).font(.system(size: 11, weight: .bold)).monospacedDigit()
                .foregroundStyle(Palette.greenInk)
                .padding(.horizontal, 4)
                .frame(minWidth: 17, minHeight: 17)
                .background(Palette.greenSolid, in: .capsule)
                .accessibilityHidden(true)
        }
    }
}

/// An icon at the top of a page, with a number.
struct CountedIcon: View {
    let icon: String
    let count: Int
    @Environment(AppServices.self) private var services

    var body: some View {
        let side: CGFloat? = services.connection.settings.look == .classic ? 44 : nil
        // The bar has a fixed height, so the icon does not grow with the text.
        Image(systemName: icon).font(.system(size: 20))
            .overlay(alignment: .topTrailing) { CountBadge(count: count).fixedSize().offset(x: 10, y: -9) }
            // In Liquid Glass, iOS gives the buttons their size.
            .frame(minWidth: side, minHeight: side).contentShape(.rect)
    }
}
