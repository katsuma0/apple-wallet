import SwiftUI
import VisionKit
import Vision
import PassCore

/// Point the camera at a card you already own and its barcode lands in your pass.
struct ScannerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onScan: (String, BarcodeFormat) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    ScannerView { message, format in
                        onScan(message, format)
                        dismiss()
                    }
                    .ignoresSafeArea(edges: .bottom)
                } else {
                    ContentUnavailableView(
                        "Camera unavailable",
                        systemImage: "camera.fill",
                        description: Text("Allow camera access in the Settings app, or type the code in by hand. The simulator has no camera, so try this on a real iPhone.")
                    )
                }
            }
            .navigationTitle("Scan a Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

private struct ScannerView: UIViewControllerRepresentable {
    let onScan: (String, BarcodeFormat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onScan: (String, BarcodeFormat) -> Void
        private var finished = false

        init(onScan: @escaping (String, BarcodeFormat) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !finished else { return }
            for item in addedItems {
                guard case .barcode(let barcode) = item, let message = barcode.payloadStringValue, !message.isEmpty else {
                    continue
                }
                finished = true
                let format: BarcodeFormat
                switch barcode.observation.symbology {
                case .qr, .microQR: format = .qr
                case .pdf417, .microPDF417: format = .pdf417
                case .aztec: format = .aztec
                case .codabar: format = .codabar
                default: format = .code128
                }
                onScan(message, format)
                return
            }
        }
    }
}
