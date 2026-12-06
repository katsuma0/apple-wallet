import SwiftUI
import PassKit
import PassCore

struct PassEditorView: View {
    @EnvironmentObject private var store: PassStore
    @EnvironmentObject private var certificates: CertificateStore
    @AppStorage("showAdvanced") private var showAdvanced = false

    @State private var design: PassDesign
    @State private var working = false
    @State private var alert: AlertMessage?
    @State private var walletItem: WalletItem?
    @State private var shareItem: ShareItem?
    @State private var showingScanner = false
    @State private var editingSlot: ImageSlot?
    @State private var viewingPhoto: ViewedPhoto?
    @State private var canvasSlot: ImageSlot?

    init(design: PassDesign) {
        _design = State(initialValue: design)
    }

    var body: some View {
        Form {
            Group {
                Section {
                    PassPreview(design: design)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                actions
                basics
                colors
                images
            }
            Group {
                barcode
                fields
                lockScreen
                cardPhotos
                Section {
                    Toggle("Show advanced features", isOn: $showAdvanced.animation())
                } footer: {
                    Text(showAdvanced
                         ? "Everything's on the table: field types, beacons, action buttons, batches, NFC and more."
                         : "Hidden for now: field types, beacons, action buttons, batches, NFC and other things most passes never need.")
                }
                if showAdvanced { advanced }
            }
        }
        .navigationTitle(design.title)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: design) { _, newValue in
            store.update(newValue)
        }
        .overlay {
            if working { ProgressView().controlSize(.large) }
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
        .sheet(item: $editingSlot) { slot in
            PhotoEditorView(design: $design, slot: slot)
        }
        .fullScreenCover(item: $canvasSlot) { slot in
            CanvasEditorView(design: $design, slot: slot)
        }
        .sheet(item: $viewingPhoto) { photo in
            PhotoViewer(title: photo.title, data: photo.data)
        }
        .sheet(isPresented: $showingScanner) {
            ScannerSheet { message, format in
                var code = design.barcode ?? PassBarcode()
                code.message = message
                code.format = format
                code.altText = (format == .code128 || format == .codabar) ? message : ""
                design.barcode = code
            }
        }
    }

    // MARK: Sections

    private var actions: some View {
        Section {
            Button {
                export(toWallet: true)
            } label: {
                Label("Add to Apple Wallet", systemImage: "wallet.pass")
            }
            Button {
                export(toWallet: false)
            } label: {
                Label("Share .pkpass File", systemImage: "square.and.arrow.up")
            }
        } footer: {
            if certificates.identity == nil {
                Text("Both need your Pass Type ID certificate. Import it in Settings on the main screen.")
            } else {
                Text("Already added this one? Adding again updates the copy in Wallet.")
            }
        }
        .disabled(working)
    }

    private var basics: some View {
        Section {
            Picker("Style", selection: $design.style) {
                ForEach(PassStyle.allCases) { Text($0.displayName).tag($0) }
            }
            if design.style == .boardingPass {
                Picker("Transit", selection: $design.transitType) {
                    ForEach(TransitType.allCases) { Text($0.displayName).tag($0) }
                }
            }
            if design.style == .generic, showAdvanced || design.isPoster {
                Toggle("Poster layout (iOS 27)", isOn: Binding(
                    get: { design.usesPosterLayout ?? false },
                    set: { design.usesPosterLayout = $0 }
                ))
            }
            LabeledContent("Logo text") {
                TextField("Shown next to the logo", text: $design.logoText).multilineTextAlignment(.trailing)
            }
            if showAdvanced {
                LabeledContent("Organization") {
                    TextField("Who issued it", text: $design.organizationName).multilineTextAlignment(.trailing)
                }
                LabeledContent("Description") {
                    TextField("For VoiceOver", text: $design.passDescription).multilineTextAlignment(.trailing)
                }
            }
        } header: {
            Text("Basics")
        } footer: {
            Text(shapeNote)
        }
    }

    private var shapeNote: String {
        switch design.style {
        case .coupon: return "Shape: Wallet gives coupons torn, perforated edges on the top and bottom."
        case .eventTicket: return "Shape: Wallet cuts a half-circle notch out of the top of event tickets."
        case .boardingPass: return "Shape: Wallet cuts a small notch into the left and right edges of boarding passes, about a quarter of the way down, like a tear-off stub."
        case .generic, .storeCard: return "Shape: a plain rounded card. Want torn edges or a notch? Switch the style to Coupon or Event Ticket. The style is the only thing that changes the outline."
        }
    }

    private var photoForColors: Data? {
        for slot in [ImageSlot.strip, .background, .thumbnail, .logo] where design.imageSlots.contains(slot) {
            if let data = design.images[slot.rawValue] { return data }
        }
        return nil
    }

    private var colors: some View {
        Section("Colors") {
            ColorPicker("Background", selection: $design.backgroundColor.asColor, supportsOpacity: false)
            ColorPicker("Text", selection: $design.foregroundColor.asColor, supportsOpacity: false)
            ColorPicker("Labels", selection: $design.labelColor.asColor, supportsOpacity: false)
            if design.isPoster {
                ColorPicker("Footer", selection: Binding(
                    get: { (design.footerColor ?? design.backgroundColor).color },
                    set: { design.footerColor = RGBColor($0) }
                ), supportsOpacity: false)
                Toggle("Fade photo into footer", isOn: Binding(
                    get: { design.fadeIntoFooter ?? false },
                    set: { design.fadeIntoFooter = $0 }
                ))
                if design.images[ImageSlot.background.rawValue] != nil {
                    Button {
                        if let color = PassImages.posterFooterColor(for: design) {
                            design.footerColor = color
                            design.fadeIntoFooter = true
                        }
                    } label: {
                        Label("Blend Footer with Photo", systemImage: "wand.and.stars")
                    }
                }
            }
            if let photo = photoForColors {
                Button {
                    if let palette = PassImages.palette(from: photo) {
                        design.backgroundColor = palette.background
                        design.foregroundColor = palette.foreground
                        design.labelColor = palette.label
                    }
                } label: {
                    Label("Match Colors to Photo", systemImage: "eyedropper")
                }
            }
        }
    }

    private var images: some View {
        Section {
            ForEach(design.imageSlots) { slot in
                ImagePickRow(
                    title: slot.displayName,
                    hint: slot.hint,
                    data: Binding(
                        get: { design.images[slot.rawValue] },
                        set: { newValue in
                            design.images[slot.rawValue] = newValue
                            design.imageEdits?[slot.rawValue] = nil
                            design.canvases?[slot.rawValue] = nil
                        }
                    ),
                    actionTitle: PassImages.isEditable(slot) ? "Edit Photo" : nil,
                    action: { editingSlot = slot }
                )
            }
            if let slot = design.canvasSlot {
                Button {
                    canvasSlot = slot
                } label: {
                    Label("Free-Form Canvas", systemImage: "scribble.variable")
                }
            }
        } header: {
            Text("Images")
        } footer: {
            Text(design.canvasSlot == nil
                 ? imageFooter + " Want to place text and photos anywhere, at any angle? Switch to Store Card, Coupon or Event Ticket to get a canvas."
                 : imageFooter + " The canvas lets you place text and photos anywhere on the \(design.canvasSlot?.displayName.lowercased() ?? "image"), at any angle, in any font.")
        }
    }

    private var imageFooter: String {
        if design.isPoster {
            return "Your Background photo fills the top three quarters of the card. Wallet keeps the bottom as a footer for a barcode or an Auxiliary field, and you can't push the photo into it. Wallet can't make that footer see-through, so use Blend Footer with Photo under Colors to hide the seam. Older iPhones get the plain generic layout."
        }
        switch design.style {
        case .eventTicket:
            return "Tap a photo, then Edit Photo to zoom and reposition it. Use a strip, or a background plus thumbnail. Wallet won't show all three."
        default:
            return "Tap a photo, then Edit Photo to zoom and reposition it. Skip the icon and you get a lettered one."
        }
    }

    private var barcode: some View {
        Section {
            Toggle("Show a barcode", isOn: Binding(
                get: { design.barcode != nil },
                set: { design.barcode = $0 ? (design.barcode ?? PassBarcode()) : nil }
            ))
            if design.barcode != nil {
                let code = Binding(get: { design.barcode ?? PassBarcode() }, set: { design.barcode = $0 })
                Picker("Format", selection: code.format) {
                    ForEach(BarcodeFormat.allCases) { Text($0.displayName).tag($0) }
                }
                TextField("What the code says", text: code.message, axis: .vertical)
                    .lineLimit(1...6)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Text under the code (optional)", text: code.altText)
                    .autocorrectionDisabled()
                Button {
                    showingScanner = true
                } label: {
                    Label("Scan an Existing Card", systemImage: "barcode.viewfinder")
                }
            }
        } header: {
            Text("Barcode")
        } footer: {
            Text("Wallet draws QR, PDF417, Aztec and Code 128, plus Codabar on iOS 27. Scanned EAN, UPC or Code 39 cards get re-encoded as Code 128, which most scanners read just as well. The preview shows Codabar as Code 128 bars.")
        }
    }

    private var fields: some View {
        Section {
            fieldLink("Header", hint: "Top right corner. Stays visible when passes are stacked, so put the thing you glance at here. Up to 3, but 1 looks best.", fields: $design.headerFields, alignment: true)
            fieldLink("Primary", hint: design.style == .boardingPass
                      ? "Boarding passes take two: origin and destination. The label is the city, the value is the big code."
                      : "The big one. Only the first shows on most styles.", fields: $design.primaryFields, alignment: false)
            fieldLink("Secondary", hint: "The row under the primary field. Up to 4.", fields: $design.secondaryFields, alignment: true)
            fieldLink("Auxiliary", hint: "One more row under secondary. Up to 4, or 5 on boarding passes.", fields: $design.auxiliaryFields, alignment: true)
            fieldLink("Back", hint: "The details screen behind the (i) button. No limit. Phone numbers, links and addresses become tappable.", fields: $design.backFields, alignment: false, multiline: true)
        } header: {
            Text("Text")
        }
    }

    private func fieldLink(_ title: String, hint: String, fields: Binding<[PassField]>, alignment: Bool, multiline: Bool = false) -> some View {
        NavigationLink {
            FieldListEditor(title: title, hint: hint, allowsAlignment: alignment, multiline: multiline, fields: fields)
        } label: {
            LabeledContent(title, value: "\(fields.wrappedValue.count)")
        }
    }

    private var lockScreen: some View {
        Section {
            NavigationLink {
                LocationsEditor(locations: $design.locations)
            } label: {
                LabeledContent("Places", value: "\(design.locations.count)")
            }
            if showAdvanced {
                NavigationLink {
                    BeaconsEditor(beacons: $design.beacons)
                } label: {
                    LabeledContent("iBeacons", value: "\(design.beacons.count)")
                }
                Toggle("Relevant date", isOn: $design.relevantDate.isOn)
                if design.relevantDate != nil {
                    DatePicker("Show on", selection: $design.relevantDate.orNow)
                }
            }
            Toggle("Expires", isOn: $design.expirationDate.isOn)
            if design.expirationDate != nil {
                DatePicker("Expires on", selection: $design.expirationDate.orNow)
                Toggle("Remind me the day before", isOn: Binding(
                    get: { design.expiryReminder ?? false },
                    set: { isOn in
                        design.expiryReminder = isOn
                        if isOn { Reminders.askPermission() }
                    }
                ))
            }
        } header: {
            Text("Lock Screen")
        } footer: {
            Text("Wallet puts the pass on your lock screen when you're near one of its places.")
        }
    }

    private var cardPhotos: some View {
        Section {
            ForEach(["cardFront", "cardBack"], id: \.self) { key in
                let title = key == "cardFront" ? "Front of Card" : "Back of Card"
                ImagePickRow(
                    title: title,
                    hint: "A photo of the real thing, for when someone asks to see it.",
                    data: Binding(get: { design.images[key] }, set: { design.images[key] = $0 }),
                    actionTitle: "View Full Size",
                    actionSymbol: "arrow.up.left.and.arrow.down.right",
                    action: {
                        if let data = design.images[key] { viewingPhoto = ViewedPhoto(title: title, data: data) }
                    }
                )
            }
        } header: {
            Text("Card Photos")
        } footer: {
            Text("These stay in this app. Wallet only shows text on the back of a pass, so they aren't part of the pass itself.")
        }
    }

    private var advanced: some View {
        Section {
            NavigationLink {
                FeaturedActionsEditor(actions: Binding(
                    get: { design.featuredActions ?? [] },
                    set: { design.featuredActions = $0 }
                ))
            } label: {
                LabeledContent("Action Buttons", value: "\(design.featuredActions?.count ?? 0)")
            }
            NavigationLink("Make a Batch") {
                BatchView(design: design)
            }
            Toggle("Block sharing", isOn: $design.sharingProhibited)
            Toggle("Mark as void", isOn: $design.voided)
            if design.style == .eventTicket || design.style == .boardingPass {
                LabeledContent("Group ID") {
                    TextField("Stacks matching passes", text: $design.groupingIdentifier)
                        .multilineTextAlignment(.trailing)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            NavigationLink("NFC") {
                NFCEditor(nfc: $design.nfc)
            }
            NavigationLink("Update Server") {
                WebServiceEditor(url: $design.webServiceURL, token: $design.authenticationToken)
            }
            LabeledContent("Serial") {
                Text(design.serialNumber).font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
            }
            Button("New Serial Number") {
                design.serialNumber = UUID().uuidString
            }
        } header: {
            Text("Advanced")
        } footer: {
            Text("Wallet treats a new serial number as a brand new pass, so you can keep both versions.")
        }
    }

    // MARK: Export

    @MainActor
    private func export(toWallet: Bool) {
        working = true
        Task {
            defer { working = false }
            do {
                let data = try await PassExporter.export(design, certificates: certificates)
                // Once it's in Wallet or shared, keep it even if you never edited it, so you can update it later.
                store.keep(design.id)
                if toWallet {
                    let pass = try PKPass(data: data)
                    let library = PKPassLibrary()
                    if library.containsPass(pass) {
                        if library.replacePass(with: pass) {
                            alert = AlertMessage(title: "Updated", body: "The copy in Wallet now matches this design.")
                        } else {
                            alert = AlertMessage(title: "Couldn't update", body: "Wallet refused the update. Delete the old pass in Wallet and add it again.")
                        }
                    } else if PKAddPassesViewController.canAddPasses() {
                        walletItem = WalletItem(passes: [pass])
                    } else {
                        alert = AlertMessage(title: "No Wallet here", body: "This device can't add passes. Share the file to an iPhone instead.")
                    }
                } else {
                    shareItem = ShareItem(urls: [try PassExporter.temporaryFile(for: data, named: design.title)])
                }
            } catch {
                var message = PassExporter.describe(error)
                if design.isPoster, (error as NSError).domain == PKPassKitErrorDomain {
                    message = await PassExporter.diagnosePoster(design, certificates: certificates)
                }
                alert = AlertMessage(title: "That didn't work", body: message)
            }
        }
    }
}

struct AlertMessage: Identifiable {
    let id = UUID()
    let title: String
    let body: String
}

struct WalletItem: Identifiable {
    let id = UUID()
    let passes: [PKPass]
}

struct ShareItem: Identifiable {
    let id = UUID()
    let urls: [URL]
}

struct ViewedPhoto: Identifiable {
    let id = UUID()
    let title: String
    let data: Data
}

struct AddPassView: UIViewControllerRepresentable {
    let passes: [PKPass]

    func makeUIViewController(context: Context) -> UIViewController {
        PKAddPassesViewController(passes: passes) ?? UIViewController()
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
