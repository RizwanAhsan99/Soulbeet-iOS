import SwiftUI

@main
struct SoulbeetApp: App {
    @State private var session: SessionService
    @State private var sync: SyncService
    @State private var signIn: SignInModel
    @Environment(\.scenePhase) private var phase

    init() {
        let session = SessionService()
        _session = State(initialValue: session)
        _sync = State(initialValue: SyncService(session: session))
        _signIn = State(initialValue: SignInModel(session: session))
    }

    var body: some Scene {
        WindowGroup {
            // Unit tests run inside the app. They must not open the real library.
            if NSClassFromString("XCTestCase") == nil { content }
        }
        .onChange(of: phase, initial: true) { sync.screenChanged(isOnScreen: phase != .background) }
        .onChange(of: session.state) { sync.sessionChanged() }
    }

    private var content: some View {
        // Not a Group: that would start again with every other screen.
        ZStack {
            switch session.state {
            case .opening:
                ProgressView()
            case .signedOut:
                SignInScreen(model: signIn)
            case .signedIn(let account), .ended(let account):
                LibraryScreen(session: session, sync: sync, signIn: signIn, account: account)
            case .failed(let text):
                ContentUnavailableView {
                    Label("Could Not Open Your Library", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(text)
                    Text("Nothing was deleted.")
                } actions: {
                    Button("Try Again") { Task { await session.start() } }
                }
            }
        }
        .task { await session.start() }
    }
}
