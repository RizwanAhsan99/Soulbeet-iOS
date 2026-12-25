import SoulbeetCore
import SwiftUI

/// How much room the downloads take, and how much they may.
struct StorageRows: View {
    @Environment(AppServices.self) private var services
    @State private var error: String?

    var body: some View {
        if let stats = services.downloads.stats {
            VStack(alignment: .leading, spacing: 8) {
                Text("\(sizeText(stats.totalAudioBytes)) of \(sizeText(stats.maxAudioBytes)) used").role(.mono)
                ProgressView(value: min(1, Double(stats.totalAudioBytes) / Double(max(stats.maxAudioBytes, 1))))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            Picker("Storage Limit", selection: Binding { stats.maxAudioBytes } set: { setLimit($0) }) {
                ForEach(DownloadService.limits, id: \.self) { Text(sizeText($0)).tag($0) }
            }
            .alert("Limit Not Changed", isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) {
            } message: {
                Text(error ?? "")
            }
        }
    }

    private func setLimit(_ bytes: UInt64) {
        Task {
            do {
                try await services.downloads.setLimit(bytes)
            } catch FfiError.AudioStorageFull {
                let needed = services.downloads.stats?.pinnedAudioBytes ?? 0
                error = "Your downloads need \(sizeText(needed)). Remove some first."
            } catch {
                self.error = plainText(error)
            }
        }
    }
}
