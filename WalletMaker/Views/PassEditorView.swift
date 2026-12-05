import SwiftUI
import PassKit
import PassCore

struct PassEditorView: View {
    @EnvironmentObject private var store: PassStore
    @EnvironmentObject private var certificates: CertificateStore

    @State private var design: PassDesign
    @State private var working = false
    @State private var alert: AlertMessage?
    @State private var walletItem: WalletItem?
    @State private var shareItem: ShareItem?
    @State private var showingScanner = false

    init(design: PassDesign) {
        _design = State(initialValue: design)
    }

    var body: some View {
        Form {
            Section {
                PassPreview(design: design)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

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

            basics
            colors
            images
            barcode
            fields
            relevance
            advanced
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
            AddPassView(pass: item.pass).ignoresSafeArea()
        }
        .sheet(item: $shareItem) { item in
            ActivityView(items: [item.url])
        }
        .sheet(isPresented: $showingScanner) {
            ScannerSheet { message, format in
                var code = design.barcode ?? PassBarcode()
                code.message = message
                code.format = format
                code.altText = format == .code128 ? message : ""
                design.barcode = code
            }
        }
    }

    // MARK: Sections

    private var basics: some View {
        Section("Basics") {
            Picker("Style", selection: $design.style) {
                ForEach(PassStyle.allCases) { Text($0.displayName).tag($0) }
            }
            if design.style == .boardingPass {
                Picker("Transit", selection: $design.transitType) {
                    ForEach(TransitType.allCases) { Text($0.displayName).tag($0) }
                }
            }
            if design.style == .generic {
                Toggle("Poster layout (iOS 27)", isOn: Binding(
                    get: { design.usesPosterLayout ?? false },
                    set: { design.usesPosterLayout = $0 }
                ))
            }
            LabeledContent("Logo text") {
                TextField("Shown next to the logo", text: $design.logoText).multilineTextAlignment(.trailing)
            }
            LabeledContent("Organization") {
                TextField("Who issued it", text: $design.organizationName).multilineTextAlignment(.trailing)
            }
            LabeledContent("Description") {
                TextField("For VoiceOver", text: $design.passDescription).multilineTextAlignment(.trailing)
            }
        }
    }

    private var colors: some View {
        Section("Colors") {
            ColorPicker("Background", selection: $design.backgroundColor.asColor, supportsOpacity: false)
            ColorPicker("Text", selection: $design.foregroundColor.asColor, supportsOpacity: false)
            ColorPicker("Labels", selection: $design.labelColor.asColor, supportsOpacity: false)
        }
    }

    private var images: some View {
        Section {
            ForEach(design.imageSlots) { slot in
                ImageSlotRow(slot: slot, data: Binding(
                    get: { design.images[slot.rawValue] },
                    set: { design.images[slot.rawValue] = $0 }
                ))
            }
        } header: {
            Text("Images")
        } footer: {
            Text(imageFooter)
        }
    }

    private var imageFooter: String {
        if design.isPoster {
            return "Experimental. Posters are new in iOS 27 and Apple hasn't documented which image file fills the card. This sends your Background photo and hopes. If it doesn't show, use the Photo Card template instead. Older iPhones get the plain generic layout."
        }
        switch design.style {
        case .eventTicket:
            return "Use a strip, or a background plus thumbnail. Wallet won't show all three. Skip the icon and you get a lettered one."
        default:
            return "Skip the icon and you get a lettered one. A strip image replaces the background color behind your primary field."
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
            Text("Wallet draws QR, PDF417, Aztec and Code 128. That's the whole list. Scanned EAN, UPC or Code 39 cards get re-encoded as Code 128, which most scanners read just as well.")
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
            Text("Fields")
        }
    }

    private func fieldLink(_ title: String, hint: String, fields: Binding<[PassField]>, alignment: Bool, multiline: Bool = false) -> some View {
        NavigationLink {
            FieldListEditor(title: title, hint: hint, allowsAlignment: alignment, multiline: multiline, fields: fields)
        } label: {
            LabeledContent(title, value: "\(fields.wrappedValue.count)")
        }
    }

    private var relevance: some View {
        Section {
            NavigationLink {
                LocationsEditor(locations: $design.locations)
            } label: {
                LabeledContent("Locations", value: "\(design.locations.count)")
            }
            NavigationLink {
                BeaconsEditor(beacons: $design.beacons)
            } label: {
                LabeledContent("iBeacons", value: "\(design.beacons.count)")
            }
            Toggle("Relevant date", isOn: $design.relevantDate.isOn)
            if design.relevantDate != nil {
                DatePicker("Show on", selection: $design.relevantDate.orNow)
            }
            Toggle("Expires", isOn: $design.expirationDate.isOn)
            if design.expirationDate != nil {
                DatePicker("Expires on", selection: $design.expirationDate.orNow)
            }
        } header: {
            Text("Lock Screen")
        } footer: {
            Text("Wallet puts the pass on your lock screen when you're near one of these places or beacons, or around the relevant date.")
        }
    }

    private var advanced: some View {
        Section {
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
                        walletItem = WalletItem(pass: pass)
                    } else {
                        alert = AlertMessage(title: "No Wallet here", body: "This device can't add passes. Share the file to an iPhone instead.")
                    }
                } else {
                    shareItem = ShareItem(url: try PassExporter.temporaryFile(for: data, named: design.title))
                }
            } catch {
                alert = AlertMessage(title: "That didn't work", body: error.localizedDescription)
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
    let pass: PKPass
}

struct ShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct AddPassView: UIViewControllerRepresentable {
    let pass: PKPass

    func makeUIViewController(context: Context) -> UIViewController {
        PKAddPassesViewController(pass: pass) ?? UIViewController()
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
