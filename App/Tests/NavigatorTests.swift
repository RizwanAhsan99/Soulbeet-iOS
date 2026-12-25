import Testing

@testable import Soulbeet

@MainActor
struct NavigatorTests {
    @Test func tabsStandInAndroidsOrder() {
        #expect(Navigator.Area.allCases == [.home, .discover, .search, .library])
    }

    @Test func theOpenTabGoesBackToItsFirstPage() {
        let navigator = Navigator()
        navigator.select(.library)
        navigator.open(.section(.albums))
        navigator.select(.home)
        navigator.select(.library)
        #expect(navigator.path(of: .library) == [.section(.albums)])
        navigator.select(.library)
        #expect(navigator.path(of: .library).isEmpty && navigator.area == .library)
    }
}
