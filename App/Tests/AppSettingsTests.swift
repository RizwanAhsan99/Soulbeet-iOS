import Foundation
import Testing

@testable import Soulbeet

@MainActor
struct AppSettingsTests {
    @Test func remembersEveryChoice() throws {
        let name = "AppSettingsTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        #expect(settings.mobileQuality == .medium && !settings.isOfflineOnly && settings.lookChoice == .glass)
        #expect(!AppSettings.isOfflineOnly(in: defaults))
        settings.mobileQuality = .low
        settings.isOfflineOnly = true
        settings.lookChoice = .classic
        #expect(settings.concurrentDownloads == 2)
        settings.concurrentDownloads = 4
        let next = AppSettings(defaults: defaults)
        #expect(next.mobileQuality == .low && next.isOfflineOnly && next.lookChoice == .classic)
        #expect(AppSettings.isOfflineOnly(in: defaults))
        #expect(next.concurrentDownloads == 4)
        for (saved, used) in [(0, 1), (9, 4)] {
            defaults.set(saved, forKey: "concurrentDownloads")
            #expect(AppSettings(defaults: defaults).concurrentDownloads == used)
        }
    }

    @Test func offlineOnlyLooksLikeNoNetwork() {
        let connection = Connection()
        connection.update(isOnline: true, isLimited: false)
        #expect(connection.isOnline)
        connection.settings.isOfflineOnly = true
        #expect(!connection.isOnline)
        // iOS reports a change of the network meanwhile.
        connection.update(isOnline: true, isLimited: true)
        #expect(!connection.isOnline)
        connection.settings.isOfflineOnly = false
        #expect(connection.isOnline)
    }
}
