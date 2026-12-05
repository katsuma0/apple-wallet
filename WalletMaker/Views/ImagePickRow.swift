import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

/// One image slot: shows what's there and lets you swap it from Photos, the camera or Files.
struct ImagePickRow: View {
    let title: String
    let hint: String
    @Binding var data: Data?
    var actionTitle: String?
    var actionSymbol = "crop"
    var action: (() -> Void)?

    @State private var photoItem: PhotosPickerItem?
    @State private var showingPhotos = false
    @State private var showingFiles = false
    @State private var showingCamera = false

    var body: some View {
        Menu {
            if data != nil, let actionTitle, let action {
                Button(action: action) {
                    Label(actionTitle, systemImage: actionSymbol)
                }
            }
            Button {
                showingPhotos = true
            } label: {
                Label("Photo Library", systemImage: "photo")
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    showingCamera = true
                } label: {
                    Label("Take Photo", systemImage: "camera")
                }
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
                    Text(title).foregroundStyle(.primary)
                    Text(hint)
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
        .fullScreenCover(isPresented: $showingCamera) {
            CameraPicker { image in
                if let raw = image.jpegData(compressionQuality: 0.92), let normalized = PassImages.normalized(raw) {
                    data = normalized
                }
            }
            .ignoresSafeArea()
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
        if let data, let image = PassImages.sourceImage(data) {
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

struct CameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Full-screen look at a stored photo.
struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let data: Data

    var body: some View {
        NavigationStack {
            Group {
                if let image = PassImages.sourceImage(data) {
                    Image(uiImage: image).resizable().scaledToFit().padding()
                } else {
                    Text("Couldn't open that photo.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
