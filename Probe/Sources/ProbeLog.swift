import Foundation
import Observation
import UIKit

/// Timestamped lines that survive a restart. Never pass it an address, a token or a password.
@MainActor @Observable
final class ProbeLog {
    private(set) var lines: [String]
    @ObservationIgnored private let file: URL

    init(file: URL = .documentsDirectory.appending(path: "probe-log.txt")) {
        self.file = file
        let saved = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        lines = saved.split(separator: "\n").map(String.init)
    }

    func note(_ text: String) { add(text) }
    func pass(_ check: String) { add("PASS  \(check)") }
    func fail(_ check: String, _ reason: String) { add("FAIL  \(check): \(reason)") }

    var report: String {
        "\(Self.version), iOS \(UIDevice.current.systemVersion)\n" + lines.joined(separator: "\n")
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Soulbeet Probe \(version) (\(build))"
    }

    private func add(_ text: String) {
        let time = Date.now.formatted(.iso8601.dateSeparator(.dash).timeSeparator(.colon).dateTimeSeparator(.space))
        lines.append("\(time)  \(text)")
        try? lines.joined(separator: "\n").write(to: file, atomically: true, encoding: .utf8)
    }
}
