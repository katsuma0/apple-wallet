import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import PassCore

struct ImageSlotRow: View {
    let slot: ImageSlot
    @Binding var data: Data?

    @State private var photoItem: PhotosPickerItem?
    @State private var showingPhotos = false
    @State private var showingFiles = false

    var body: some View {
        Menu {
            Button {
                showingPhotos = true
            } label: {
                Label("Photo Library", systemImage: "photo")
            }
            Button {
                showingFiles = true
            } label: {
                Label("Files", systemImage: "folder")
            }
            if data != nil {
                Button(role: .destructive) {
                    data = nil
                } label: {
                    Label("Remove", systemImage: "trash")
                }
            }
        } label: {
            HStack(spacing: 12) {
                thumbnail
                VStack(alignment: .leading, spacing: 2) {
                    Text(slot.displayName).foregroundStyle(.primary)
                    Text(slot.hint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "ellipsis.circle").foregroundStyle(.tint)
            }
        }
        .photosPicker(isPresented: $showingPhotos, selection: $photoItem, matching: .images)
        .fileImporter(isPresented: $showingFiles, allowedContentTypes: [.image]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let raw = try? Data(contentsOf: url), let normalized = PassImages.normalized(raw) {
                data = normalized
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let raw = try? await item.loadTransferable(type: Data.self),
                   let normalized = PassImages.normalized(raw) {
                    data = normalized
                }
                photoItem = nil
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4]))
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
    }
}
