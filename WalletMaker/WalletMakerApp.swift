import SwiftUI

@main
struct WalletMakerApp: App {
    @StateObject private var store = PassStore()
    @StateObject private var certificates = CertificateStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            PassListView()
                .environmentObject(store)
                .environmentObject(certificates)
                .onChange(of: scenePhase) { _, phase in
                    if phase != .active { store.flushPendingWrites() }
                }
        }
    }
}
