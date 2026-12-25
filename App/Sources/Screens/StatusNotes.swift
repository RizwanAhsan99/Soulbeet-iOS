import SwiftUI

/// Why the library may be out of date. Shown on Home and in Library.
struct StatusNotes: View {
    @Binding var isSigningIn: Bool
    @Environment(AppServices.self) private var services

    static func isNeeded(_ services: AppServices) -> Bool { services.hasEnded || note(services) != nil }

    var body: some View {
        if services.hasEnded {
            Label("Your session has ended. Your library stays on this iPhone.", systemImage: "person.badge.key")
            Button("Sign In Again") { isSigningIn = true }
        } else if let note = Self.note(services) {
            Label(note.text, systemImage: note.icon).foregroundStyle(.secondary)
        }
    }

    private static func note(_ services: AppServices) -> (text: String, icon: String)? {
        if services.connection.settings.isOfflineOnly { return ("Offline Only is on. Downloaded music plays.", "wifi.slash") }
        if services.isOffline { return ("Offline. Downloaded music still plays.", "wifi.slash") }
        if case .failed(let text) = services.sync.status { return (text, "exclamationmark.triangle") }
        return nil
    }
}

extension View {
    func signInAgain(isPresented: Binding<Bool>, account: Account) -> some View {
        modifier(SignInAgain(isPresented: isPresented, account: account))
    }
}

private struct SignInAgain: ViewModifier {
    @Binding var isPresented: Bool
    let account: Account
    @Environment(AppServices.self) private var services

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $isPresented) { SignInAgainSheet(model: services.signIn, account: account) }
            .onChange(of: services.hasEnded) { if !services.hasEnded { isPresented = false } }
    }
}
