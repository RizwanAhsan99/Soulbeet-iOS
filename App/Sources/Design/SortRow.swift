import SwiftUI

/// Stands above the songs of a list, tells what they are sorted by and opens the choice.
struct SortRow: View {
    let list: SortedList
    @Environment(AppServices.self) private var services
    @State private var isChoosing = false
    @ScaledMetric(relativeTo: .footnote) private var scale: CGFloat = 1

    var body: some View {
        let order = services.choices.order(of: list)
        Button { isChoosing = true } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 13 * scale, weight: .semibold))
                Text(order.key.title).role(.small, weight: .semibold)
                if order.isReversed { Image(systemName: "arrow.up").font(.system(size: 11 * scale, weight: .bold)) }
            }
            .foregroundStyle(Palette.textSecondary)
            // The whole row, because VoiceOver taps its middle.
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(.rect)
        }
        // Without it, a list draws the row as pressed.
        .buttonStyle(.borderless)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        .accessibilityLabel("Sort by, \(order.key.title)")
        .accessibilityValue(order.isReversed ? "Reversed" : "")
        .sheet(isPresented: $isChoosing) { SortPanel(list: list) { isChoosing = false } }
    }
}

struct SortPanel: View {
    let list: SortedList
    let close: () -> Void
    @Environment(AppServices.self) private var services
    @State private var height: CGFloat = 400
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let order = services.choices.order(of: list)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Sort by").role(.title).foregroundStyle(Palette.text)
                    .padding(.top, 28).padding(.bottom, 8)
                    .accessibilityAddTraits(.isHeader)
                ForEach(list.options, id: \.self) { row($0, order) }
                Text("Choose the same one again to reverse the order.").role(.small).foregroundStyle(Palette.textSecondary)
                    .padding(.vertical, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Palette.surface)
        // As high as its rows. With very large text it is as high as the screen and scrolls.
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.surface)
    }

    private func row(_ key: SortKey, _ order: ListOrder) -> some View {
        let isChosen = key == order.key
        return Button {
            services.choices.choose(key, for: list)
            close()
        } label: {
            HStack(spacing: 8) {
                Text(key.title).role(.body, weight: isChosen ? .semibold : nil)
                if isChosen, order.isReversed { Image(systemName: "arrow.up").font(.system(size: 13 * scale, weight: .bold)) }
                Spacer(minLength: 8)
                if isChosen { Image(systemName: "checkmark").font(.system(size: 16 * scale, weight: .semibold)) }
            }
            .foregroundStyle(isChosen ? Palette.green : Palette.text)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(key.title)
        .accessibilityValue(isChosen && order.isReversed ? "Reversed" : "")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}
