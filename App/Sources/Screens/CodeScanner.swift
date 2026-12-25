import AVFoundation
import SwiftUI
import VisionKit

/// Scans the pairing code on the Soulbeet website.
struct CodeScannerSheet: View {
    let onLink: (PairingLink) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var camera = Camera.asking
    @State private var isWrongCode = false

    private enum Camera { case asking, ready, refused, missing }

    var body: some View {
        NavigationStack {
            Group {
                switch camera {
                case .asking: ProgressView()
                case .ready: scanner
                case .refused:
                    unavailable("Soulbeet may not use the camera. Allow it in Settings, or use the pairing code instead.") {
                        Button("Open Settings") {
                            if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
                        }
                    }
                case .missing:
                    unavailable("Scanning does not work on this device. Use the pairing code instead.") {}
                }
            }
            .navigationTitle("Scan a Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .task {
            guard DataScannerViewController.isSupported else { return camera = .missing }
            camera = await AVCaptureDevice.requestAccess(for: .video) ? .ready : .refused
        }
    }

    private var scanner: some View {
        CodeScanner { text in
            if let link = PairingLink(text) { onLink(link) } else { isWrongCode = true }
        }
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .bottom) {
            Text(isWrongCode ? "This is not a Soulbeet code." : "Point the camera at the code on the Soulbeet website.")
                .padding()
                .background(.regularMaterial, in: .rect(cornerRadius: 12))
                .padding()
        }
    }

    private func unavailable(_ text: LocalizedStringKey, @ViewBuilder actions: () -> some View) -> some View {
        ContentUnavailableView {
            Label("No Camera", systemImage: "camera")
        } description: {
            Text(text)
            Text("Enter your server address first, then tap Use a Pairing Code.")
        } actions: {
            actions()
        }
    }
}

private struct CodeScanner: UIViewControllerRepresentable {
    let onText: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onText: onText) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])], isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onText = onText
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: DataScannerViewControllerDelegate {
        var onText: (String) -> Void

        init(onText: @escaping (String) -> Void) { self.onText = onText }

        func dataScanner(
            _ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]
        ) {
            for case .barcode(let code) in addedItems {
                if let text = code.payloadStringValue { return onText(text) }
            }
        }
    }
}
