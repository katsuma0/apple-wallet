import Foundation
import PassCore

/// Keeps your pass designs on disk, one JSON file each.
@MainActor
final class PassStore: ObservableObject {
    @Published private(set) var passes: [PassDesign] = []

    private let folder: URL
    private var pendingWrites: [UUID: Task<Void, Never>] = [:]
    /// Brand new passes you haven't touched yet. They live in memory only and vanish if you leave without editing.
    private var drafts: Set<UUID> = []

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("Passes", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        load()
    }

    func add(_ design: PassDesign) {
        var copy = design
        copy.modified = Date()
        passes.insert(copy, at: 0)
        write(copy)
    }

    /// Updates the in-memory copy right away and writes to disk once you stop typing.
    /// Adds a fresh pass that only sticks around once you change something.
    func addDraft(_ design: PassDesign) {
        var copy = design
        copy.modified = Date()
        passes.insert(copy, at: 0)
        drafts.insert(copy.id)
    }

    /// Keeps a draft as is, for example once it's been added to Wallet.
    func keep(_ id: UUID) {
        guard drafts.remove(id) != nil, let design = passes.first(where: { $0.id == id }) else { return }
        write(design)
    }

    /// Throws away any new pass you opened and left without editing.
    func discardUntouchedDrafts() {
        guard !drafts.isEmpty else { return }
        passes.removeAll { drafts.contains($0.id) }
        drafts.removeAll()
    }

    func update(_ design: PassDesign) {
        drafts.remove(design.id)
        var copy = design
        copy.modified = Date()
        if let index = passes.firstIndex(where: { $0.id == copy.id }) {
            passes[index] = copy
        } else {
            passes.insert(copy, at: 0)
        }
        pendingWrites[copy.id]?.cancel()
        pendingWrites[copy.id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            self?.write(copy)
            Reminders.sync(copy)
        }
    }

    /// Brings in a design from a backup file as a brand new pass.
    func importDesign(from data: Data) throws {
        var design = try JSONDecoder().decode(PassDesign.self, from: data)
        design.id = UUID()
        design.serialNumber = UUID().uuidString
        add(design)
    }

    func backupFile(for design: PassDesign) throws -> URL {
        let safe = design.title.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespaces)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safe.isEmpty ? "Pass" : safe).walletdesign.json")
        try JSONEncoder().encode(design).write(to: url, options: .atomic)
        return url
    }

    /// Saves anything still waiting on the typing pause. Called when the app goes to the background.
    func flushPendingWrites() {
        for (id, task) in pendingWrites {
            task.cancel()
            if !drafts.contains(id), let design = passes.first(where: { $0.id == id }) {
                write(design)
                Reminders.sync(design)
            }
        }
        pendingWrites.removeAll()
    }

    func duplicate(_ design: PassDesign) {
        var copy = design
        copy.id = UUID()
        copy.serialNumber = UUID().uuidString
        add(copy)
    }

    func delete(_ design: PassDesign) {
        pendingWrites[design.id]?.cancel()
        pendingWrites[design.id] = nil
        passes.removeAll { $0.id == design.id }
        Reminders.cancel(design.id)
        try? FileManager.default.removeItem(at: fileURL(for: design.id))
    }

    private func fileURL(for id: UUID) -> URL {
        folder.appendingPathComponent("\(id.uuidString).json")
    }

    private func write(_ design: PassDesign) {
        guard let data = try? JSONEncoder().encode(design) else { return }
        try? data.write(to: fileURL(for: design.id), options: .atomic)
    }

    private func load() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        passes = files
            .filter { $0.pathExtension == "json" }
            .compactMap { try? decoder.decode(PassDesign.self, from: Data(contentsOf: $0)) }
            .sorted { $0.modified > $1.modified }
    }
}
