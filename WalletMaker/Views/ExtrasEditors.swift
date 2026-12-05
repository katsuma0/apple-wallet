import SwiftUI
import CoreLocation
import PassCore

struct LocationsEditor: View {
    @Binding var locations: [PassLocation]
    @StateObject private var fetcher = LocationFetcher()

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
        .navigationTitle("Locations")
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
