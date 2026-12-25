import SwiftUI

struct DiscoverScreen: View {
    let account: Account

    var body: some View {
        ScrollView {
            ContentUnavailableView("All Caught Up", systemImage: "sparkles",
                description: Text("Every new song has been reviewed."))
        }
        .pageTop("Discover", .first)
    }
}
