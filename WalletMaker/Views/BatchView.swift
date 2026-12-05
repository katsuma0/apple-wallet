import SwiftUI
import PassKit
import UniformTypeIdentifiers
import PassCore

/// One design, many passes. Each spreadsheet row becomes its own pass.
struct BatchView: View {
    @EnvironmentObject private var certificates: CertificateStore
    let design: PassDesign

    @State private var csv = ""
    @State private var working = false
    @State private var showingImporter = false
    @State private var alert: AlertMessage?
    @State private var walletItem: WalletItem?
    @State private var shareItem: ShareItem?

    private static let limit = 50

    private var parsed: (headers: [String], rows: [[String: String]]) {
        CSV.records(csv)
    }

    var body: some View {
        let table = parsed
        return Form {
            Section {
                Text("Put a placeholder like {name} or {seat} anywhere in this pass: a field, the logo text, the barcode. Then give it a spreadsheet whose first row names those columns. You get one pass per row.")
                    .font(.footnote)
            }

            Section {
                TextEditor(text: $csv)
                    .font(.footnote.monospaced())
                    .frame(minHeight: 150)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button {
                    showingImporter = true
                } label: {
                    Label("Import CSV File", systemImage: "doc.badge.plus")
                }
                Button {
                    csv = "name,seat\nAoi,A1\nKen,A2\nMina,A3"
                } label: {
                    Label("Fill In an Example", systemImage: "text.badge.plus")
                }
            } header: {
                Text("Spreadsheet")
            } footer: {
                Text("Paste straight from Numbers, Excel or Google Sheets. Commas and tabs both work.")
            }

            Section {
                LabeledContent("Placeholders", value: table.headers.isEmpty ? "None yet" : table.headers.map { "{\($0)}" }.joined(separator: " "))
                LabeledContent("Passes", value: "\(min(table.rows.count, Self.limit))")
                Button {
                    generate(rows: table.rows, toWallet: true)
                } label: {
                    Label("Add All to Apple Wallet", systemImage: "wallet.pass")
                }
                Button {
                    generate(rows: table.rows, toWallet: false)
                } label: {
                    Label("Share All as Files", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text(table.rows.count > Self.limit
                     ? "Only the first \(Self.limit) rows get made in one go."
                     : "Each pass gets its own serial number, so Wallet keeps them all.")
            }
            .disabled(working || table.rows.isEmpty)
        }
        .navigationTitle("Make a Batch")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if working { ProgressView().controlSize(.large) }
        }
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) {
                csv = text
            } else {
                alert = AlertMessage(title: "Couldn't read that file", body: "Save it as CSV with UTF-8 encoding and try again.")
            }
        }
        .alert(item: $alert) { message in
            Alert(title: Text(message.title), message: Text(message.body), dismissButton: .default(Text("OK")))
        }
        .sheet(item: $walletItem) { item in
            AddPassView(passes: item.passes).ignoresSafeArea()
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: item.urls)
        }
    }

    @MainActor
    private func generate(rows: [[String: String]], toWallet: Bool) {
        working = true
        Task {
            defer { working = false }
            do {
                var passes: [PKPass] = []
                var urls: [URL] = []
                for (index, row) in rows.prefix(Self.limit).enumerated() {
                    let filled = design.filled(with: row)
                    let data = try await PassExporter.export(filled, certificates: certificates)
                    if toWallet {
                        passes.append(try PKPass(data: data))
                    } else {
                        urls.append(try PassExporter.temporaryFile(for: data, named: "\(filled.title) \(index + 1)"))
                    }
                }
                if toWallet {
                    if PKAddPassesViewController.canAddPasses() {
                        walletItem = WalletItem(passes: passes)
                    } else {
                        alert = AlertMessage(title: "No Wallet here", body: "This device can't add passes. Share the files to an iPhone instead.")
                    }
                } else {
                    shareItem = ShareItem(urls: urls)
                }
            } catch {
                alert = AlertMessage(title: "That didn't work", body: PassExporter.describe(error))
            }
        }
    }
}
