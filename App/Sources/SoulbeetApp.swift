import SwiftUI

@main
struct SoulbeetApp: App {
    @State private var services = AppServices()
    @Environment(\.scenePhase) private var phase

    init() { CoreStore.enterCachesFolder() }

    var body: some Scene {
        WindowGroup {
            // Unit tests run inside the app. They must not open the real library.
            if NSClassFromString("XCTestCase") == nil { content }
        }
        .onChange(of: phase, initial: true) { services.screenChanged(isOnScreen: phase != .background) }
        .onChange(of: services.session.state) { services.sync.sessionChanged() }
    }

    private var content: some View {
        // Not a Group: that would start again with every other screen.
        ZStack {
            switch services.session.state {
            case .opening:
                ProgressView()
            case .signedOut:
                SignInScreen(model: services.signIn)
            case .signedIn(let account), .ended(let account):
                MainScreen(account: account)
            case .failed(let text):
                ContentUnavailableView {
                    Label("Could Not Open Your Library", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(text)
                    Text("Nothing was deleted.")
                } actions: {
                    Button("Try Again") { Task { await services.session.start() } }
                }
            }
        }
        .environment(services)
        .task {
            services.connection.start()
            await services.session.start()
        }
    }
}
