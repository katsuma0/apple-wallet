import SwiftUI
import CoreLocation
import MapKit
import PassCore

struct LocationsEditor: View {
    @Binding var locations: [PassLocation]
    @StateObject private var fetcher = LocationFetcher()
    @State private var showingSearch = false

    var body: some View {
        Form {
            ForEach($locations) { $location in
                Section {
                    LabeledContent("Latitude") {
                        TextField("0.0", value: $location.latitude, format: .number.precision(.fractionLength(0...6)))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numbersAndPunctuation)
                    }
                    LabeledContent("Longitude") {
                        TextField("0.0", value: $location.longitude, format: .number.precision(.fractionLength(0...6)))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numbersAndPunctuation)
                    }
                    TextField("Lock screen message (optional)", text: $location.relevantText)
                    Button("Remove", role: .destructive) {
                        locations.removeAll { $0.id == location.id }
                    }
                }
            }

            Section {
                Button {
                    showingSearch = true
                } label: {
                    Label("Search for a Place", systemImage: "magnifyingglass")
                }
                Button {
                    fetcher.request { coordinate in
                        locations.append(PassLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
                    }
                } label: {
                    Label("Add Where I Am Right Now", systemImage: "location")
                }
                Button {
                    locations.append(PassLocation())
                } label: {
                    Label("Add by Coordinates", systemImage: "plus")
                }
            } footer: {
                if fetcher.failed {
                    Text("Couldn't get your location. Check location access for this app in the Settings app.")
                } else {
                    Text("Wallet reads the first 10. Stand at the gym door, tap the first button, and your pass will pop up every time you walk in.")
                }
            }
            .disabled(locations.count >= 10)
        }
        .navigationTitle("Places")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingSearch) {
            PlaceSearchView { place in
                if locations.count < 10 { locations.append(place) }
            }
        }
    }
}

/// Type a place name, tap a result, done. No coordinates to copy.
struct PlaceSearchView: View {
    @Environment(\.dismiss) private var dismiss
    let onPick: (PassLocation) -> Void

    @State private var query = ""
    @State private var results: [MKMapItem] = []
    @State private var searching = false
    @State private var searched = false

    var body: some View {
        NavigationStack {
            List {
                if searching {
                    ProgressView().frame(maxWidth: .infinity)
                } else if searched && results.isEmpty {
                    Text("Nothing found. Try a street address or a more specific name.")
                        .foregroundStyle(.secondary)
                }
                ForEach(results, id: \.self) { item in
                    Button {
                        let coordinate = item.placemark.coordinate
                        onPick(PassLocation(latitude: coordinate.latitude, longitude: coordinate.longitude, relevantText: item.name ?? ""))
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name ?? "Unnamed place").foregroundStyle(.primary)
                            if let address = item.placemark.title, !address.isEmpty {
                                Text(address).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Gym, cafe, address")
            .onSubmit(of: .search) { search() }
            .navigationTitle("Find a Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        searching = true
        Task {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = text
            let response = try? await MKLocalSearch(request: request).start()
            results = response?.mapItems ?? []
            searching = false
            searched = true
        }
    }
}

struct FeaturedActionsEditor: View {
    @Binding var actions: [FeaturedAction]

    var body: some View {
        Form {
            ForEach($actions) { $action in
                Section {
                    Picker("Button", selection: $action.type) {
                        ForEach(FeaturedAction.types, id: \.value) { type in
                            Text(type.name).tag(type.value)
                        }
                    }
                    TextField("https://example.com or tel:+15550100", text: $action.url)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button("Remove", role: .destructive) {
                        actions.removeAll { $0.id == action.id }
                    }
                }
            }

            Section {
                Button {
                    actions.append(FeaturedAction())
                } label: {
                    Label("Add Button", systemImage: "plus")
                }
                .disabled(actions.count >= 2)
            } footer: {
                Text("New in iOS 27. Wallet shows up to two shortcut buttons on the pass, like Shop or Call. Wallet picks the icon and wording from the type. You supply where it goes. Older iPhones ignore these.")
            }
        }
        .navigationTitle("Action Buttons")
        .navigationBarTitleDisplayMode(.inline)
    }
}

final class LocationFetcher: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var failed = false

    private let manager = CLLocationManager()
    private var completion: ((CLLocationCoordinate2D) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    func request(_ completion: @escaping (CLLocationCoordinate2D) -> Void) {
        failed = false
        self.completion = completion
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            fail()
        default:
            manager.requestLocation()
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard completion != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            fail()
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        DispatchQueue.main.async {
            self.completion?(coordinate)
            self.completion = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        fail()
    }

    private func fail() {
        DispatchQueue.main.async {
            self.failed = true
            self.completion = nil
        }
    }
}

struct BeaconsEditor: View {
    @Binding var beacons: [PassBeacon]

    var body: some View {
        Form {
            ForEach($beacons) { $beacon in
                Section {
                    TextField("Proximity UUID", text: $beacon.proximityUUID)
                        .font(.footnote.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                    LabeledContent("Major") {
                        TextField("Any", value: $beacon.major, format: .number.grouping(.never))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                    }
                    LabeledContent("Minor") {
                        TextField("Any", value: $beacon.minor, format: .number.grouping(.never))
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                    }
                    TextField("Lock screen message (optional)", text: $beacon.relevantText)
                    Button("Remove", role: .destructive) {
                        beacons.removeAll { $0.id == beacon.id }
                    }
                } footer: {
                    if !beacon.proximityUUID.isEmpty, UUID(uuidString: beacon.proximityUUID) == nil {
                        Text("That's not a valid UUID yet, so this beacon gets skipped.")
                    }
                }
            }

            Section {
                Button {
                    beacons.append(PassBeacon())
                } label: {
                    Label("Add Beacon", systemImage: "plus")
                }
            } footer: {
                Text("Got a Bluetooth iBeacon at home or in your car? Put its UUID here and the pass shows up when you're in range.")
            }
        }
        .navigationTitle("iBeacons")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NFCEditor: View {
    @Binding var nfc: PassNFC?

    var body: some View {
        Form {
            Section {
                Toggle("Include NFC payload", isOn: Binding(
                    get: { nfc != nil },
                    set: { nfc = $0 ? (nfc ?? PassNFC()) : nil }
                ))
            } footer: {
                Text("Straight talk: this only works if Apple has approved your developer account for NFC passes and issued you an NFC-enabled Pass Type ID certificate. Without that, Wallet rejects the whole pass. Leave this off unless you have that approval. A pass also can't clone a hotel key, transit card or door fob. Apple doesn't allow it, full stop.")
            }

            if nfc != nil {
                let value = Binding(get: { nfc ?? PassNFC() }, set: { nfc = $0 })
                Section {
                    TextField("Message sent to the reader (64 bytes max)", text: value.message, axis: .vertical)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("Reader's public key (Base64 X.509 ECDH P-256)", text: value.encryptionPublicKey, axis: .vertical)
                        .font(.footnote.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Toggle("Require Face ID or passcode", isOn: value.requiresAuthentication)
                } footer: {
                    Text("Both the message and the key are required. If either is empty the NFC block is left out.")
                }
            }
        }
        .navigationTitle("NFC")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct WebServiceEditor: View {
    @Binding var url: String
    @Binding var token: String

    var body: some View {
        Form {
            Section {
                TextField("https://example.com/passes", text: $url)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                TextField("Authentication token (16+ characters)", text: $token)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("Generate Token") {
                    token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
                }
            } footer: {
                Text("Only fill this in if you run your own server that speaks Apple's PassKit web service protocol and can push updates. Most people don't. Leave it blank and edit the pass here instead. It must be https and the token needs 16 characters or more, otherwise both are left out.")
            }
        }
        .navigationTitle("Update Server")
        .navigationBarTitleDisplayMode(.inline)
    }
}
