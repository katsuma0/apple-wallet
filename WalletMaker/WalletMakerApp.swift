import SwiftUI

@main
struct WalletMakerApp: App {
    @StateObject private var store = PassStore()
    @StateObject private var certificates = CertificateStore()

    var body: some Scene {
        WindowGroup {
            PassListView()
                .environmentObject(store)
                .environmentObject(certificates)
        }
    }
}
