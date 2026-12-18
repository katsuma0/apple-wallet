import SwiftUI
import UniformTypeIdentifiers
import PassCore

struct PassListView: View {
    @EnvironmentObject private var store: PassStore
    @EnvironmentObject private var certificates: CertificateStore

    @State private var path: [UUID] = []
    @State private var showingTemplates = false
    @State private var showingSettings = false
    @State private var showingImporter = false
    @State private var importAfterSettings = false
    @State private var shareItem: ShareItem?
    @State private var alert: AlertMessage?
    @AppStorage("seenWelcome") private var seenWelcome = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.passes.isEmpty {
                    ContentUnavailableView {
                        Label("No passes yet", systemImage: "wallet.pass")
                    } description: {
                        Text("Turn a photo, a loyalty card or anything you like into a pass in Apple Wallet.")
                    } actions: {
                        Button {
                            showingTemplates = true
                        } label: {
                            Label("Make a Pass", systemImage: "plus")
                                .font(.headline)
                                .padding(.horizontal, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                } else {
                    List {
                        if !certificates.canSign {
                            Section {
                                Button {
                                    showingSettings = true
                                } label: {
                                    Label("You can design passes, but adding them to Wallet needs one more setup step. Tap to finish.", systemImage: "exclamationmark.triangle")
                                        .font(.footnote)
                                }
                            }
                        }
                        Section {
                        ForEach(store.passes) { design in
                            NavigationLink(value: design.id) {
                                PassRow(design: design)
                            }
                            .contextMenu {
                                Button {
                                    store.duplicate(design)
                                } label: {
                                    Label("Duplicate", systemImage: "plus.square.on.square")
                                }
                                Button {
                                    if let url = try? store.backupFile(for: design) {
                                        shareItem = ShareItem(urls: [url])
                                    }
                                } label: {
                                    Label("Back Up or Send Design", systemImage: "square.and.arrow.up")
                                }
                                Button(role: .destructive) {
                                    store.delete(design)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    store.delete(design)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button {
                                    store.duplicate(design)
                                } label: {
                                    Label("Duplicate", systemImage: "plus.square.on.square")
                                }
                                .tint(.indigo)
                            }
                        }
                        } footer: {
                            Text("Press and hold a pass to back it up or send the design to a friend.")
                        }
                    }
                }
            }
            .navigationTitle("My Passes")
            .navigationDestination(for: UUID.self) { id in
                if let design = store.passes.first(where: { $0.id == id }) {
                    PassEditorView(design: design)
                } else {
                    Text("That pass is gone.")
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingTemplates = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New pass")
                }
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    try store.importDesign(from: Data(contentsOf: url))
                } catch {
                    alert = AlertMessage(title: "Not a design file", body: "Pick a .walletdesign.json file that this app exported.")
                }
            }
            .onChange(of: path) { _, newPath in
                if newPath.isEmpty { store.discardUntouchedDrafts() }
            }
            .sheet(item: $shareItem) { item in
                ActivityView(items: item.urls)
            }
            .alert(item: $alert) { message in
                Alert(title: Text(message.title), message: Text(message.body), dismissButton: .default(Text("OK")))
            }
            .sheet(isPresented: $showingTemplates) {
                TemplatePicker { design in
                    store.addDraft(design)
                    path = [design.id]
                }
            }
            .sheet(isPresented: $showingSettings, onDismiss: {
                // Open the file picker only once Settings has fully closed, or SwiftUI drops the request.
                if importAfterSettings {
                    importAfterSettings = false
                    showingImporter = true
                }
            }) {
                SettingsView(onImportDesign: {
                    importAfterSettings = true
                    showingSettings = false
                })
            }
            .sheet(isPresented: Binding(get: { !seenWelcome }, set: { if !$0 { seenWelcome = true } })) {
                WelcomeView { seenWelcome = true }
                    .interactiveDismissDisabled()
            }
        }
    }
}

private struct PassRow: View {
    let design: PassDesign

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 8)
                .fill(design.backgroundColor.color)
                .frame(width: 44, height: 56)
                .overlay {
                    Text(String(design.title.prefix(1)).uppercased())
                        .font(.title3.bold())
                        .foregroundStyle(design.foregroundColor.color)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(design.title).font(.headline)
                Text(design.style.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

private struct TemplatePicker: View {
    @Environment(\.dismiss) private var dismiss
    let onPick: (PassDesign) -> Void

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    group("Photos", PassTemplate.all.filter(\.isPhoto))
                    group("Cards and Tickets", PassTemplate.all.filter { !$0.isPhoto })
                    Text("Make passes for your own stuff. A pass you make here won't get you onto a plane or into a venue, and copying someone else's ticket or ID isn't okay.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
            }
            .navigationTitle("What are you making?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func group(_ title: String, _ templates: [PassTemplate]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold())
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(templates) { template in
                    Button {
                        let design = template.make()
                        dismiss()
                        onPick(design)
                    } label: {
                        TemplateTile(template: template)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct TemplateTile: View {
    let template: PassTemplate

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle(cornerRadius: 12)
                .fill(template.tint.color.gradient)
                .frame(height: 84)
                .overlay {
                    Image(systemName: template.symbol)
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                }
            Text(template.name).font(.headline)
            Text(template.blurb)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(3, reservesSpace: true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(template.blurb)
    }
}

/// Shown once on first launch.
private struct WelcomeView: View {
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            Image(systemName: "wallet.pass.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
            Text("Make your own Wallet passes")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 18) {
                step("square.grid.2x2", "Pick a starting point", "A photo, a loyalty card, a ticket, or a blank card.")
                step("photo", "Make it yours", "Add photos, words, colors and a barcode. The preview updates as you go.")
                step("wallet.pass", "Add it to Wallet", "One tap and it sits next to your other cards.")
            }
            Spacer()
            Button {
                onDone()
            } label: {
                Text("Get Started")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(28)
    }

    private func step(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
