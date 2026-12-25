import SwiftUI

/// What a list is sorted by, as a part of the menu at the top right.
struct SortOptions: View {
    let list: SortedList
    @Environment(AppServices.self) private var services

    var body: some View {
        let order = services.choices.order(of: list)
        Section("Sort by") {
            ForEach(list.options, id: \.self) { key in
                let isChosen = key == order.key
                // A toggle, because it has the check mark. Choosing the same one again turns the order around.
                Toggle(isOn: Binding(get: { isChosen }, set: { _ in services.choices.choose(key, for: list) })) {
                    Text(key.title)
                    if isChosen { Text(order.isReversed ? "Reversed" : "Choose again to reverse") }
                }
            }
        }
    }
}

/// The button of pages that have nothing else in their menu.
struct SortMenu: View {
    let list: SortedList

    var body: some View {
        Menu("More", systemImage: "ellipsis") { SortOptions(list: list) }
    }
}
