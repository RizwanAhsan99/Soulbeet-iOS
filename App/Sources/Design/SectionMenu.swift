import SwiftUI

protocol MenuSection: CaseIterable, Hashable where AllCases: RandomAccessCollection {
    var title: String { get }
    var icon: String { get }
}

/// Chooses which part of a page is shown.
struct SectionMenu<Section: MenuSection>: View {
    @Binding var section: Section

    var body: some View {
        Menu {
            Picker("Section", selection: $section) {
                ForEach(Section.allCases, id: \.self) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: section.icon).font(.system(size: 18)).foregroundStyle(Palette.green).frame(width: 22)
                Text(section.title).role(.title).foregroundStyle(Palette.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.textSecondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 56)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Section")
        .accessibilityValue(section.title)
        .accessibilityAddTraits(.isButton)
    }
}
