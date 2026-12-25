import Testing

@testable import Soulbeet

@MainActor
struct NavigatorTests {
    @Test func searchStandsApartInLiquidGlass() {
        #expect(Navigator.Area.order(in: .glass) == [.home, .discover, .library, .activity, .search])
        #expect(Navigator.Area.order(in: .classic) == [.home, .discover, .search, .library, .activity])
    }

    @Test func everyTabIsInBothLooks() {
        for look in Look.allCases { #expect(Set(Navigator.Area.order(in: look)) == Set(Navigator.Area.allCases)) }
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
