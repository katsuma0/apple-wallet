import SwiftUI
import PhotosUI
import PassCore

/// Draws a canvas. The editor and the final export both use this exact view, so they can't disagree.
struct CanvasContent: View {
    let canvas: CanvasDesign
    let size: CGSize
    var selected: UUID?
    var onSelect: ((UUID?) -> Void)?
    var onDrag: ((UUID, CGSize, Bool) -> Void)?

    var body: some View {
        ZStack {
            canvas.background.color
                .onTapGesture { onSelect?(nil) }
            ForEach(canvas.layers) { layer in
                layerView(layer)
                    .opacity(layer.opacity)
                    .overlay {
                        if layer.id == selected {
                            Rectangle()
                                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                                .foregroundStyle(.white)
                                .shadow(color: .black, radius: 1)
                                .padding(-5)
                        }
                    }
                    .rotationEffect(.degrees(layer.rotation))
                    .onTapGesture { onSelect?(layer.id) }
                    .gesture(
                        DragGesture(coordinateSpace: .named("canvas"))
                            .onChanged { onDrag?(layer.id, $0.translation, false) }
                            .onEnded { onDrag?(layer.id, $0.translation, true) }
                    )
                    .position(x: layer.x * size.width, y: layer.y * size.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .coordinateSpace(name: "canvas")
    }

    @ViewBuilder
    private func layerView(_ layer: CanvasLayer) -> some View {
        switch layer.kind {
        case .text:
            Text(layer.text.isEmpty ? " " : layer.text)
                .font(CanvasFonts.font(for: layer))
                .foregroundStyle(layer.color.color)
                .multilineTextAlignment(.center)
                .fixedSize()
        case .image:
            if let data = layer.imageData, let image = PassImages.sourceImage(data) {
                let width = max(8, size.width * layer.widthFraction)
                switch layer.mask {
                case .none:
                    Image(uiImage: image).resizable().scaledToFit().frame(width: width)
                case .rounded:
                    Image(uiImage: image).resizable().scaledToFit().frame(width: width)
                        .clipShape(RoundedRectangle(cornerRadius: width * 0.1))
                case .circle:
                    Image(uiImage: image).resizable().scaledToFill().frame(width: width, height: width)
                        .clipShape(Circle())
                }
            }
        }
    }
}

enum CanvasFonts {
    static let choices: [(value: String, name: String)] = [
        ("", "System"), (".rounded", "Rounded"), (".serif", "Serif"), (".mono", "Monospaced"),
        ("Avenir Next", "Avenir Next"), ("Futura", "Futura"), ("Gill Sans", "Gill Sans"),
        ("Helvetica Neue", "Helvetica Neue"), ("Georgia", "Georgia"), ("Baskerville", "Baskerville"),
        ("Didot", "Didot"), ("Copperplate", "Copperplate"), ("American Typewriter", "American Typewriter"),
        ("Courier New", "Courier New"), ("Marker Felt", "Marker Felt"), ("Noteworthy", "Noteworthy"),
        ("Bradley Hand", "Bradley Hand"), ("Chalkduster", "Chalkduster"), ("Snell Roundhand", "Snell Roundhand"),
        ("Zapfino", "Zapfino"), ("Papyrus", "Papyrus")
    ]

    static func font(for layer: CanvasLayer) -> Font {
        let size = CGFloat(layer.size)
        var font: Font
        switch layer.fontName {
        case "": font = .system(size: size)
        case ".rounded": font = .system(size: size, design: .rounded)
        case ".serif": font = .system(size: size, design: .serif)
        case ".mono": font = .system(size: size, design: .monospaced)
        default: font = .custom(layer.fontName, fixedSize: size)
        }
        if layer.bold { font = font.bold() }
        if layer.italic { font = font.italic() }
        return font
    }
}

/// Free-form layout: drop text and photos anywhere, at any angle, and it becomes the pass image.
struct CanvasEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var design: PassDesign
    let slot: ImageSlot

    @State private var canvas = CanvasDesign()
    @State private var original = CanvasDesign()
    @State private var loaded = false
    @State private var selected: UUID?
    @State private var dragStart: CGPoint?
    @State private var pinchStart: Double?
    @State private var rotateStart: Double?
    @State private var photoItem: PhotosPickerItem?
    @State private var showingPhotos = false

    private var size: CGSize { PassImages.layout(for: slot, design: design).size }

    private var selectedIndex: Int? {
        canvas.layers.firstIndex { $0.id == selected }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    stage
                    HStack(spacing: 12) {
                        Button {
                            addText()
                        } label: {
                            Label("Text", systemImage: "textformat")
                        }
                        Button {
                            showingPhotos = true
                        } label: {
                            Label("Photo", systemImage: "photo")
                        }
                        ColorPicker("Backdrop", selection: $canvas.background.asColor, supportsOpacity: false)
                            .fixedSize()
                    }
                    .buttonStyle(.bordered)

                    if let index = selectedIndex {
                        controls(for: index)
                    } else {
                        Text(canvas.layers.isEmpty
                             ? "Add some text or a photo to get going."
                             : "Tap anything on the canvas to select it. Drag to move, pinch to resize, twist with two fingers to rotate.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Divider()
                    Text("On your pass").font(.headline)
                    PassPreview(design: design).padding(.horizontal)
                    Text("Wallet still draws its own logo, fields and barcode around this area. For a pure custom look, clear the Primary field so nothing sits on top.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                        .padding(.bottom, 24)
                }
                .padding(.top)
            }
            .navigationTitle("Canvas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        commit()
                        dismiss()
                    }
                }
            }
            .photosPicker(isPresented: $showingPhotos, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let raw = try? await item.loadTransferable(type: Data.self),
                       let normalized = PassImages.normalized(raw, maxDimension: 900) {
                        var layer = CanvasLayer(kind: .image)
                        layer.imageData = normalized
                        canvas.layers.append(layer)
                        selected = layer.id
                    }
                    photoItem = nil
                }
            }
            .onAppear(perform: load)
            .task(id: canvas) {
                // Refresh the pass preview shortly after you stop fiddling.
                try? await Task.sleep(nanoseconds: 350_000_000)
                if !Task.isCancelled { await commit() }
            }
        }
    }

    // MARK: Canvas

    private var stage: some View {
        let fit = min(1, (UIScreen.main.bounds.width - 32) / size.width)
        return CanvasContent(
            canvas: canvas,
            size: size,
            selected: selected,
            onSelect: { selected = $0 },
            onDrag: { id, translation, ended in
                guard let index = canvas.layers.firstIndex(where: { $0.id == id }) else { return }
                if selected != id { selected = id }
                let start = dragStart ?? CGPoint(x: canvas.layers[index].x, y: canvas.layers[index].y)
                if dragStart == nil { dragStart = start }
                canvas.layers[index].x = min(max(Double(start.x) + Double(translation.width / size.width), -0.2), 1.2)
                canvas.layers[index].y = min(max(Double(start.y) + Double(translation.height / size.height), -0.2), 1.2)
                if ended { dragStart = nil }
            }
        )
        .overlay(alignment: .topLeading) {
            if design.isPoster && slot == .background {
                // Everything under this line sits behind Wallet's footer.
                VStack(spacing: 0) {
                    Color.clear.frame(height: size.height * PassImages.footerLine)
                    ZStack(alignment: .top) {
                        Color.black.opacity(0.45)
                        Text("Wallet's footer covers this part")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.top, 6)
                    }
                    .overlay(alignment: .top) {
                        Rectangle()
                            .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                            .foregroundStyle(.white)
                            .frame(height: 1)
                    }
                }
                .frame(width: size.width, height: size.height)
                .allowsHitTesting(false)
            }
        }
        .scaleEffect(fit, anchor: .topLeading)
        .frame(width: size.width * fit, height: size.height * fit, alignment: .topLeading)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8).strokeBorder(.secondary.opacity(0.5))
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    guard let index = selectedIndex else { return }
                    let layer = canvas.layers[index]
                    let start = pinchStart ?? (layer.kind == .text ? layer.size : layer.widthFraction)
                    if pinchStart == nil { pinchStart = start }
                    let scaled = start * Double(value.magnification)
                    if layer.kind == .text {
                        canvas.layers[index].size = min(max(scaled, 8), 220)
                    } else {
                        canvas.layers[index].widthFraction = min(max(scaled, 0.05), 3)
                    }
                }
                .onEnded { _ in pinchStart = nil }
        )
        .simultaneousGesture(
            RotateGesture()
                .onChanged { value in
                    guard let index = selectedIndex else { return }
                    let start = rotateStart ?? canvas.layers[index].rotation
                    if rotateStart == nil { rotateStart = start }
                    var angle = start + value.rotation.degrees
                    while angle > 180 { angle -= 360 }
                    while angle < -180 { angle += 360 }
                    canvas.layers[index].rotation = angle
                }
                .onEnded { _ in rotateStart = nil }
        )
    }

    // MARK: Controls

    @ViewBuilder
    private func controls(for index: Int) -> some View {
        let layer = $canvas.layers[index]
        VStack(spacing: 12) {
            if layer.wrappedValue.kind == .text {
                TextField("Text", text: layer.text, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(1...4)
                HStack {
                    Picker("Font", selection: layer.fontName) {
                        ForEach(CanvasFonts.choices, id: \.value) { choice in
                            Text(choice.name).tag(choice.value)
                        }
                    }
                    .pickerStyle(.menu)
                    Spacer()
                    Toggle(isOn: layer.bold) { Image(systemName: "bold") }
                        .toggleStyle(.button)
                        .accessibilityLabel("Bold")
                    Toggle(isOn: layer.italic) { Image(systemName: "italic") }
                        .toggleStyle(.button)
                        .accessibilityLabel("Italic")
                    ColorPicker("Text color", selection: layer.color.asColor, supportsOpacity: false)
                        .labelsHidden()
                }
                slider("Size", symbol: "textformat.size", value: layer.size, range: 8...220)
            } else {
                Picker("Crop", selection: layer.mask) {
                    ForEach(CanvasLayer.Mask.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                slider("Size", symbol: "arrow.up.left.and.arrow.down.right", value: layer.widthFraction, range: 0.05...3)
            }
            slider("Angle", symbol: "rotate.right", value: layer.rotation, range: -180...180)
            slider("Opacity", symbol: "circle.lefthalf.filled", value: layer.opacity, range: 0.1...1)

            HStack {
                Button {
                    move(index, by: 1)
                } label: {
                    Label("Forward", systemImage: "square.2.layers.3d.top.filled")
                }
                .disabled(index >= canvas.layers.count - 1)
                Button {
                    move(index, by: -1)
                } label: {
                    Label("Back", systemImage: "square.2.layers.3d.bottom.filled")
                }
                .disabled(index == 0)
                Button {
                    var copy = canvas.layers[index]
                    copy.id = UUID()
                    copy.x = min(copy.x + 0.05, 1)
                    copy.y = min(copy.y + 0.08, 1)
                    canvas.layers.append(copy)
                    selected = copy.id
                } label: {
                    Label("Copy", systemImage: "plus.square.on.square")
                }
                Button(role: .destructive) {
                    selected = nil
                    canvas.layers.remove(at: index)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
        }
        .padding(.horizontal)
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

    // MARK: Actions

    private func addText() {
        var layer = CanvasLayer(kind: .text)
        layer.color = design.foregroundColor
        layer.size = min(34, Double(size.height) * 0.3)
        canvas.layers.append(layer)
        selected = layer.id
    }

    private func move(_ index: Int, by step: Int) {
        let target = index + step
        guard canvas.layers.indices.contains(target) else { return }
        canvas.layers.swapAt(index, target)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let saved = design.canvases?[slot.rawValue] {
            canvas = saved
        } else {
            var fresh = CanvasDesign()
            fresh.background = design.backgroundColor
            // Start from the photo that's already in this slot, so nothing you had gets thrown away.
            if let existing = design.images[slot.rawValue] {
                var layer = CanvasLayer(kind: .image)
                layer.imageData = existing
                layer.widthFraction = 1
                fresh.layers = [layer]
            }
            canvas = fresh
        }
        original = canvas
    }

    /// Flattens the canvas into the slot's image. Skipped until you've actually changed something.
    @MainActor
    private func commit() {
        guard loaded, canvas != original || design.canvases?[slot.rawValue] != nil else { return }
        // Templates arrive with a canvas but no picture yet, so render once even when nothing changed.
        guard design.canvases?[slot.rawValue] != canvas || design.images[slot.rawValue] == nil else { return }
        let renderer = ImageRenderer(content: CanvasContent(canvas: canvas, size: size))
        renderer.scale = 3
        guard let data = renderer.uiImage?.pngData() else { return }
        var canvases = design.canvases ?? [:]
        canvases[slot.rawValue] = canvas
        design.canvases = canvases
        design.images[slot.rawValue] = data
        design.imageEdits?[slot.rawValue] = nil
    }
}
