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
                    addButton
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
                }
                look
                photos
                words
            }
            Group {
                barcode
                reminders
                Section {
                    Toggle("Show advanced features", isOn: $showAdvanced.animation())
                } footer: {
                    Text(showAdvanced
                         ? "Everything's on the table now. Turn this off to tidy the screen back up."
                         : "Extra options most passes never need: label colors, text formatting, card photos, batches and more.")
                }
                if showAdvanced {
                    cardPhotos
                    advanced
                }
            }
        }
        .navigationTitle(design.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        export(toWallet: false)
                    } label: {
                        Label("Share Pass File", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        store.duplicate(design)
                    } label: {
                        Label("Duplicate", systemImage: "plus.square.on.square")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("More")
                .disabled(working)
            }
        }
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

    private var addButton: some View {
        VStack(spacing: 6) {
            Button {
                export(toWallet: true)
            } label: {
                Label("Add to Apple Wallet", systemImage: "wallet.pass.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .disabled(working)
            Text(certificates.canSign
                 ? "Already added it? Tap again to update the copy in Wallet."
                 : "Signing isn't set up yet. Open Settings on the main screen.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var look: some View {
        Section {
            Picker("Pass type", selection: $design.style) {
                ForEach(PassStyle.allCases) { Text($0.displayName).tag($0) }
            }
            if design.style == .boardingPass {
                Picker("Travel by", selection: $design.transitType) {
                    ForEach(TransitType.allCases) { Text($0.displayName).tag($0) }
                }
            }
            if design.style == .generic {
                Toggle("Big photo layout", isOn: Binding(
                    get: { design.usesPosterLayout ?? false },
                    set: { design.usesPosterLayout = $0 }
                ))
            }
            LabeledContent("Title") {
                TextField("Next to the logo", text: $design.logoText).multilineTextAlignment(.trailing)
            }
            ColorPicker("Background", selection: $design.backgroundColor.asColor, supportsOpacity: false)
            ColorPicker("Text", selection: $design.foregroundColor.asColor, supportsOpacity: false)
            if showAdvanced {
                ColorPicker("Labels", selection: $design.labelColor.asColor, supportsOpacity: false)
                LabeledContent("Issued by") {
                    TextField("Shown on the lock screen", text: $design.organizationName).multilineTextAlignment(.trailing)
                }
                LabeledContent("Description") {
                    TextField("Read out by VoiceOver", text: $design.passDescription).multilineTextAlignment(.trailing)
                }
            }
            if design.isPoster {
                ColorPicker("Bottom bar", selection: Binding(
                    get: { (design.footerColor ?? design.backgroundColor).color },
                    set: { design.footerColor = RGBColor($0) }
                ), supportsOpacity: false)
                if design.images[ImageSlot.background.rawValue] != nil {
                    Toggle("Fade photo into bottom bar", isOn: Binding(
                        get: { design.fadeIntoFooter ?? false },
                        set: { design.fadeIntoFooter = $0 }
                    ))
                    Button {
                        if let color = PassImages.posterFooterColor(for: design) {
                            design.footerColor = color
                            design.fadeIntoFooter = true
                        }
                    } label: {
                        Label("Blend Bottom Bar with Photo", systemImage: "wand.and.stars")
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
        } header: {
            Text("Look")
        } footer: {
            Text(lookNote)
        }
    }

    private var lookNote: String {
        if design.isPoster {
            return "iOS 27 and later. Your photo covers most of the card and Wallet keeps a solid bar along the bottom. Older iPhones show a plain card."
        }
        switch design.style {
        case .coupon: return "Coupons get torn, perforated edges on the top and bottom."
        case .eventTicket: return "Tickets get a half-circle notch cut out of the top."
        case .boardingPass: return "Boarding passes get a small notch on each side, like a tear-off stub."
        case .generic, .storeCard: return "A plain rounded card. Pick Coupon or Ticket for a different outline."
        }
    }

    private var photoForColors: Data? {
        for slot in [ImageSlot.strip, .background, .thumbnail, .logo] where design.imageSlots.contains(slot) {
            if let data = design.images[slot.rawValue] { return data }
        }
        return nil
    }

    private var photos: some View {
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
                    Label("Design It Yourself", systemImage: "scribble.variable")
                }
            }
        } header: {
            Text("Photos")
        } footer: {
            Text(photosNote)
        }
    }

    private var photosNote: String {
        var note = "Tap a photo for options. Edit Photo lets you zoom and move it."
        if design.style == .eventTicket {
            note += " Use a banner, or a background plus a side photo. Wallet won't show all three."
        }
        if design.canvasSlot != nil {
            note += " Design It Yourself lets you put text and photos anywhere, at any angle, in any font."
        }
        return note
    }

    private var words: some View {
        Section {
            fieldLink("Top corner", hint: "Stays visible even when your passes are stacked, so put the thing you check most here. One item looks best.", fields: $design.headerFields, alignment: true)
            fieldLink(design.style == .boardingPass ? "From and to" : "Main text", hint: design.style == .boardingPass
                      ? "Add two: where you leave from and where you're going. The label is the city, the text is the big code."
                      : "The big text. Only the first one shows on most pass types.", fields: $design.primaryFields, alignment: false)
            fieldLink("Middle row", hint: "The row under the main text. Up to 4.", fields: $design.secondaryFields, alignment: true)
            fieldLink("Bottom row", hint: "One more row. Up to 4. On a big photo layout this is the text in the bottom bar.", fields: $design.auxiliaryFields, alignment: true)
            fieldLink("Back of pass", hint: "Shown when you tap the info button in Wallet. Add as much as you like. Phone numbers, links and addresses become tappable.", fields: $design.backFields, alignment: false, multiline: true)
        } header: {
            Text("Words")
        }
    }

    private func fieldLink(_ title: String, hint: String, fields: Binding<[PassField]>, alignment: Bool, multiline: Bool = false) -> some View {
        NavigationLink {
            FieldListEditor(title: title, hint: hint, allowsAlignment: alignment, multiline: multiline, fields: fields)
        } label: {
            LabeledContent(title, value: fields.wrappedValue.isEmpty ? "None" : "\(fields.wrappedValue.count)")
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
                Button {
                    showingScanner = true
                } label: {
                    Label("Scan a Card You Own", systemImage: "barcode.viewfinder")
                }
                TextField("Or type what the code says", text: code.message, axis: .vertical)
                    .lineLimit(1...6)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Picker("Kind", selection: code.format) {
                    ForEach(BarcodeFormat.allCases) { Text($0.displayName).tag($0) }
                }
                TextField("Text under the code (optional)", text: code.altText)
                    .autocorrectionDisabled()
            }
        } header: {
            Text("Barcode")
        } footer: {
            if design.barcode != nil {
                Text("Store cards with an ordinary product barcode get redrawn as Code 128. Checkout scanners read it just the same.")
            }
        }
    }

    private var reminders: some View {
        Section {
            NavigationLink {
                LocationsEditor(locations: $design.locations)
            } label: {
                LabeledContent("Show near places", value: design.locations.isEmpty ? "None" : "\(design.locations.count)")
            }
            if showAdvanced {
                NavigationLink {
                    BeaconsEditor(beacons: $design.beacons)
                } label: {
                    LabeledContent("iBeacons", value: "\(design.beacons.count)")
                }
                Toggle("Show around a date", isOn: $design.relevantDate.isOn)
                if design.relevantDate != nil {
                    DatePicker("Date", selection: $design.relevantDate.orNow)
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
            Text("Your iPhone brings the pass up on the lock screen when you're near one of its places.")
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
                LabeledContent("Action buttons", value: "\(design.featuredActions?.count ?? 0)")
            }
            NavigationLink("Make Many From a Spreadsheet") {
                BatchView(design: design)
            }
            Toggle("Block sharing", isOn: $design.sharingProhibited)
            Toggle("Mark as used up", isOn: $design.voided)
            if design.style == .eventTicket || design.style == .boardingPass {
                LabeledContent("Group ID") {
                    TextField("Stacks matching passes", text: $design.groupingIdentifier)
                        .multilineTextAlignment(.trailing)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
            }
            Button("Start Fresh in Wallet") {
                design.serialNumber = UUID().uuidString
            }
        } header: {
            Text("Advanced")
        } footer: {
            Text("Start Fresh gives the pass a new ID, so the next Add to Wallet makes a second copy instead of updating the old one.")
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
                alert = AlertMessage(title: "That didn't work", body: PassExporter.describe(error))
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
