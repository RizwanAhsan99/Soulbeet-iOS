import SwiftUI

struct AccountScreen: View {
    let account: Account
    @Environment(AppServices.self) private var services
    @Environment(\.dismiss) private var dismiss
    @State private var isLeaving = false
    @State private var loss: Loss?
    @State private var isAskingToLeave = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("User", value: account.username)
                    LabeledContent("Server", value: account.server.host() ?? "")
                }
                Section {
                    Button("Sign Out", role: .destructive) { Task { await askToLeave() } }.disabled(isLeaving)
                }
            }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .alert("Sign Out?", isPresented: $isAskingToLeave) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) { Task { await leave() } }
        } message: {
            Text(lossText(loss))
        }
        .alert("Could Not Sign Out", isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) {
        } message: {
            Text(error ?? "")
        }
    }

    private func askToLeave() async {
        isLeaving = true
        defer { isLeaving = false }
        // A drop that can still be undone counts too.
        await services.edits.sendDrop()
        loss = await services.session.whatWouldBeLost()
        if loss?.isNothing == true { await leave() } else { isAskingToLeave = true }
    }

    private func leave() async {
        do { try await services.session.signOut() } catch { self.error = plainText(error) }
    }
}
