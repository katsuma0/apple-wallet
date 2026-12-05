import SwiftUI
import PassCore

struct PassListView: View {
    @EnvironmentObject private var store: PassStore
    @EnvironmentObject private var certificates: CertificateStore

    @State private var path: [UUID] = []
    @State private var showingTemplates = false
    @State private var showingSettings = false

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if store.passes.isEmpty {
                    ContentUnavailableView {
                        Label("No passes yet", systemImage: "wallet.pass")
                    } description: {
                        Text("Tap the plus and build your first one. Loyalty cards are the quickest win.")
                    } actions: {
                        Button("Make a Pass") { showingTemplates = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        if certificates.identity == nil {
                            Section {
                                Button {
                                    showingSettings = true
                                } label: {
                                    Label("You can design passes now, but you can't add them to Wallet until you import a certificate. Tap to fix that.", systemImage: "exclamationmark.triangle")
                                        .font(.footnote)
                                }
                            }
                        }
                        ForEach(store.passes) { design in
                            NavigationLink(value: design.id) {
                                PassRow(design: design)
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
                    }
                }
            }
            .navigationTitle("Wallet Maker")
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
            .sheet(isPresented: $showingTemplates) {
                TemplatePicker { design in
                    store.add(design)
                    path = [design.id]
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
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

    var body: some View {
        NavigationStack {
            List(PassTemplate.all) { template in
                Button {
                    let design = template.make()
                    dismiss()
                    onPick(design)
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: template.symbol)
                            .font(.title2)
                            .frame(width: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name).font(.headline)
                            Text(template.blurb)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .foregroundStyle(.primary)
            }
            .navigationTitle("Pick a starting point")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
