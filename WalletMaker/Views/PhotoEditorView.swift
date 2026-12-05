import SwiftUI
import PassCore

/// Frame a photo for one slot and watch the whole pass update underneath.
struct PhotoEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var design: PassDesign
    let slot: ImageSlot

    @State private var dragStart: ImageEdit?
    @State private var zoomStart: Double?

    private var edit: ImageEdit {
        design.imageEdits?[slot.rawValue] ?? ImageEdit()
    }

    private func update(_ change: (inout ImageEdit) -> Void) {
        var value = edit
        change(&value)
        var all = design.imageEdits ?? [:]
        all[slot.rawValue] = value
        design.imageEdits = all
    }

    private func binding(_ keyPath: WritableKeyPath<ImageEdit, Double>) -> Binding<Double> {
        Binding(get: { edit[keyPath: keyPath] }, set: { newValue in update { $0[keyPath: keyPath] = newValue } })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    canvas
                    Text(design.isPoster && slot == .background
                         ? "Drag to move. Pinch or slide to zoom. Wallet hides roughly the bottom fifth of a poster photo behind its footer, so keep the good stuff higher up."
                         : "Drag to move. Pinch or slide to zoom.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    VStack(spacing: 12) {
                        slider("Zoom", symbol: "plus.magnifyingglass", value: binding(\.zoom), range: 1...6)
                        slider("Brightness", symbol: "sun.max", value: binding(\.brightness), range: -0.5...0.5)
                        slider("Color", symbol: "drop", value: binding(\.saturation), range: 0...2)
                        Button("Reset") {
                            update { $0 = ImageEdit() }
                        }
                    }
                    .padding(.horizontal)

                    Divider()
                    Text("On your pass")
                        .font(.headline)
                    PassPreview(design: design)
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                }
                .padding(.top)
            }
            .navigationTitle("Edit \(slot.displayName)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear {
                // Opening the editor commits the slot to a framed crop, so what you see here is what gets exported.
                if design.imageEdits?[slot.rawValue] == nil { update { _ in } }
            }
        }
    }

    private var canvas: some View {
        let box = PassImages.layout(for: slot, design: design).size
        return Color.black
            .aspectRatio(box.width / box.height, contentMode: .fit)
            .frame(maxWidth: 340, maxHeight: 320)
            .overlay {
                GeometryReader { geometry in
                    if let image = PassImages.preview(slot, design: design) {
                        Image(uiImage: image)
                            .resizable()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                            .contentShape(Rectangle())
                            .gesture(drag(canvasWidth: geometry.size.width, boxWidth: box.width))
                            .simultaneousGesture(pinch)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.5))
            }
            .padding(.horizontal)
    }

    private func drag(canvasWidth: CGFloat, boxWidth: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let start = dragStart ?? edit
                if dragStart == nil { dragStart = start }
                let spill = PassImages.spill(for: slot, design: design)
                let scale = boxWidth / max(canvasWidth, 1)
                let moveX = Double(value.translation.width * scale)
                let moveY = Double(value.translation.height * scale)
                update { current in
                    if spill.width > 0.5 {
                        current.offsetX = min(max(start.offsetX + 2 * moveX / Double(spill.width), -1), 1)
                    }
                    if spill.height > 0.5 {
                        current.offsetY = min(max(start.offsetY + 2 * moveY / Double(spill.height), -1), 1)
                    }
                }
            }
            .onEnded { _ in dragStart = nil }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = zoomStart ?? edit.zoom
                if zoomStart == nil { zoomStart = start }
                update { $0.zoom = min(max(start * Double(value.magnification), 1), 6) }
            }
            .onEnded { _ in zoomStart = nil }
    }

    private func slider(_ title: String, symbol: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(.secondary)
                .accessibilityLabel(title)
            Slider(value: value, in: range)
        }
    }
}
