import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var certificates: CertificateStore
    var onImportDesign: () -> Void = {}
    @State private var useOwnCertificate = false

    private enum ImportKind { case p12, intermediate }

    @State private var importKind: ImportKind = .p12
    @State private var showingImporter = false
    @State private var pendingP12: Data?
    @State private var showingPassword = false
    @State private var password = ""
    @State private var message: AlertMessage?

    var body: some View {
        NavigationStack {
            Form {
                if SigningService.isAvailable {
                    Section {
                        Label(certificates.identity == nil
                              ? "Ready. Passes are signed for you when you add them."
                              : "Using your own certificate.", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                        Toggle("Use my own developer certificate", isOn: Binding(
                            get: { useOwnCertificate || certificates.identity != nil },
                            set: { useOwnCertificate = $0 }
                        ))
                    } header: {
                        Text("Signing")
                    } footer: {
                        Text("Wallet only accepts signed passes. The app sends a list of file fingerprints to be signed, never your photos or words. Developers can sign with their own certificate instead.")
                    }
                }

                if !SigningService.isAvailable || useOwnCertificate || certificates.identity != nil {
                    certificateSections
                }

                Section("Your Designs") {
                    Button {
                        onImportDesign()
                    } label: {
                        Label("Import a Design File", systemImage: "square.and.arrow.down")
                    }
                }

                Section {
                    Link(destination: AppConfig.privacyPolicyURL) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                    Link(destination: AppConfig.supportURL) {
                        Label("Help and Support", systemImage: "questionmark.circle")
                    }
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                } header: {
                    Text("About")
                } footer: {
                    Text("Wallet Maker isn't made by Apple. Apple Wallet is a trademark of Apple Inc.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showingImporter,
                allowedContentTypes: importKind == .p12 ? [.pkcs12] : [.x509Certificate, .data]
            ) { result in
                handleImport(result)
            }
            .alert("Certificate Password", isPresented: $showingPassword) {
                SecureField("Password", text: $password)
                Button("Import") { finishP12Import() }
                Button("Cancel", role: .cancel) {
                    pendingP12 = nil
                    password = ""
                }
            } message: {
                Text("The password you set when you exported the .p12.")
            }
            .alert(item: $message) { message in
                Alert(title: Text(message.title), message: Text(message.body), dismissButton: .default(Text("OK")))
            }
        }
    }

    @ViewBuilder
    private var certificateSections: some View {
        Section {
            if let identity = certificates.identity {
                LabeledContent("Pass Type ID", value: identity.info.userID ?? "Unknown")
                LabeledContent("Team ID", value: identity.info.organizationalUnit ?? "Unknown")
                if let expiry = identity.info.notAfter {
                    LabeledContent("Expires") {
                        Text(expiry.formatted(date: .abbreviated, time: .omitted))
                            .foregroundStyle(expiry < Date() ? Color.red : Color.secondary)
                    }
                }
                Button("Remove Certificate", role: .destructive) {
                    certificates.removeIdentity()
                }
            } else {
                Label("No certificate yet", systemImage: "xmark.seal")
                    .foregroundStyle(.secondary)
            }
            Button {
                importKind = .p12
                showingImporter = true
            } label: {
                Label(certificates.identity == nil ? "Import .p12 File" : "Replace .p12 File", systemImage: "square.and.arrow.down")
            }
        } header: {
            Text("Signing Certificate")
        } footer: {
            Text("It's stored in this phone's keychain and never leaves the device.")
        }

        Section("How to get one") {
            step(1, "You need a paid Apple Developer account. There's no way around this. Wallet only opens passes signed by one.")
            step(2, "At developer.apple.com, go to Certificates, IDs & Profiles, then Identifiers. Add a Pass Type ID like pass.com.yourname.wallet.")
            step(3, "Under Certificates, make a Pass Type ID Certificate for it. Your Mac's Keychain Access creates the signing request it asks for.")
            step(4, "Download the .cer and double-click it. In Keychain Access, find it under My Certificates, right-click, and export it as a .p12 with a password.")
            step(5, "AirDrop the .p12 to this phone, save it to Files, and import it above.")
        }

        Section {
            if certificates.hasCustomIntermediate {
                Button("Go Back to Apple's Default", role: .destructive) {
                    certificates.removeCustomIntermediate()
                }
            }
            Button {
                importKind = .intermediate
                showingImporter = true
            } label: {
                Label("Import WWDR .cer", systemImage: "doc.badge.plus")
            }
        } header: {
            Text("Apple Intermediate Certificate")
        } footer: {
            Text(certificates.hasCustomIntermediate
                 ? "You're using your own WWDR certificate."
                 : "The app downloads Apple's WWDR G4 certificate the first time you export. You only need this if export complains about a mismatch.")
        }
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)").font(.footnote.bold()).foregroundStyle(.tint)
            Text(text).font(.footnote)
        }
    }

    private func handleImport(_ result: Result<URL, Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            message = AlertMessage(title: "Couldn't read that file", body: "Try saving it to On My iPhone first.")
            return
        }
        switch importKind {
        case .p12:
            pendingP12 = data
            password = ""
            showingPassword = true
        case .intermediate:
            do {
                try certificates.importIntermediate(data)
            } catch {
                message = AlertMessage(title: "Not a certificate", body: error.localizedDescription)
            }
        }
    }

    private func finishP12Import() {
        guard let data = pendingP12 else { return }
        do {
            try certificates.importP12(data, password: password)
        } catch {
            message = AlertMessage(title: "Import failed", body: error.localizedDescription)
        }
        pendingP12 = nil
        password = ""
    }
}
