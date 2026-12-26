import SwiftUI

protocol MenuSection: CaseIterable, Hashable where AllCases: RandomAccessCollection {
    var title: String { get }
    var icon: String { get }
}

/// Chooses which part of a page is shown.
struct SectionMenu<Section: MenuSection>: View {
    @Binding var section: Section
    /// What is going on in a part, in a few words.
    var note: (Section) -> String? = { _ in nil }
    @Environment(AppServices.self) private var services

    var body: some View {
        if services.connection.settings.look == .classic {
            ActionMenu {
                ForEach(Array(Section.allCases), id: \.self) { item in
                    MenuChoice(title: item.title, detail: note(item), icon: item.icon, isChosen: item == section) { section = item }
                }
            } label: {
                card.contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement()
            .accessibilityLabel("Section").accessibilityValue(section.title).accessibilityAddTraits(.isButton)
        } else {
            card.accessibilityHidden(true).overlay { SectionButton(section: $section, note: note) }
        }
    }

    private var card: some View {
        HStack(spacing: 12) {
            Image(systemName: section.icon).font(.system(size: 18)).foregroundStyle(Palette.green).frame(width: 22)
            Text(section.title).role(.title).foregroundStyle(Palette.text)
            Spacer(minLength: 8)
            Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.textSecondary)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(minHeight: 56)
        .card()
    }
}

/// The part that is touched. SwiftUI opens the menu of a wide button in its middle, this one below the arrow.
private struct SectionButton<Section: MenuSection>: UIViewRepresentable {
    @Binding var section: Section
    let note: (Section) -> String?

    func makeUIView(context: Context) -> TrailingMenuButton {
        let button = TrailingMenuButton(type: .custom)
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = "Section"
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentHuggingPriority(.defaultLow, for: .vertical)
        return button
    }

    func updateUIView(_ button: TrailingMenuButton, context: Context) {
        button.accessibilityValue = section.title
        button.menu = UIMenu(
            options: .singleSelection,
            children: Section.allCases.map { item in
                UIAction(
                    title: item.title, subtitle: note(item), image: UIImage(systemName: item.icon),
                    state: item == section ? .on : .off
                ) { _ in section = item }
            })
    }
}

final class TrailingMenuButton: UIButton {
    override func menuAttachmentPoint(for configuration: UIContextMenuConfiguration) -> CGPoint {
        CGPoint(x: effectiveUserInterfaceLayoutDirection == .leftToRight ? bounds.maxX : bounds.minX, y: bounds.maxY)
    }
}
