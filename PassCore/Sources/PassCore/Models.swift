import Foundation

public enum PassStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case generic, storeCard, coupon, eventTicket, boardingPass

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .generic: return "Generic"
        case .storeCard: return "Store Card"
        case .coupon: return "Coupon"
        case .eventTicket: return "Event Ticket"
        case .boardingPass: return "Boarding Pass"
        }
    }

    /// Image slots Wallet actually draws for this style. Anything else gets ignored.
    public var supportedImages: [ImageSlot] {
        switch self {
        case .generic: return [.icon, .logo, .thumbnail]
        case .storeCard, .coupon: return [.icon, .logo, .strip]
        case .eventTicket: return [.icon, .logo, .strip, .background, .thumbnail]
        case .boardingPass: return [.icon, .logo, .footer]
        }
    }
}

public enum TransitType: String, Codable, CaseIterable, Sendable, Identifiable {
    case air = "PKTransitTypeAir"
    case boat = "PKTransitTypeBoat"
    case bus = "PKTransitTypeBus"
    case train = "PKTransitTypeTrain"
    case generic = "PKTransitTypeGeneric"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .air: return "Air"
        case .boat: return "Boat"
        case .bus: return "Bus"
        case .train: return "Train"
        case .generic: return "Other"
        }
    }
}

public enum BarcodeFormat: String, Codable, CaseIterable, Sendable, Identifiable {
    case qr = "PKBarcodeFormatQR"
    case pdf417 = "PKBarcodeFormatPDF417"
    case aztec = "PKBarcodeFormatAztec"
    case code128 = "PKBarcodeFormatCode128"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .qr: return "QR Code"
        case .pdf417: return "PDF417"
        case .aztec: return "Aztec"
        case .code128: return "Code 128"
        }
    }
}

public enum ImageSlot: String, Codable, CaseIterable, Sendable, Identifiable {
    case icon, logo, strip, thumbnail, background, footer

    public var id: String { rawValue }

    public var displayName: String { rawValue.capitalized }

    public var hint: String {
        switch self {
        case .icon: return "Shows on the lock screen and in notifications. Square."
        case .logo: return "Top left corner of the pass. Wide and short."
        case .strip: return "The big banner behind the primary fields."
        case .thumbnail: return "Small photo on the right side. Great for a face or a product."
        case .background: return "Full-card photo. Blurred on event tickets, sharp on posters."
        case .footer: return "Thin image right above the barcode. Boarding passes only."
        }
    }
}

public enum FieldAlignment: String, Codable, CaseIterable, Sendable, Identifiable {
    case natural = "PKTextAlignmentNatural"
    case left = "PKTextAlignmentLeft"
    case center = "PKTextAlignmentCenter"
    case right = "PKTextAlignmentRight"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .natural: return "Auto"
        case .left: return "Left"
        case .center: return "Center"
        case .right: return "Right"
        }
    }
}

public enum FieldKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case text, date, number, currency

    public var id: String { rawValue }
    public var displayName: String { rawValue.capitalized }
}

public struct RGBColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public var cssString: String {
        func channel(_ v: Double) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return "rgb(\(channel(red)), \(channel(green)), \(channel(blue)))"
    }

    public static let white = RGBColor(red: 1, green: 1, blue: 1)
    public static let black = RGBColor(red: 0, green: 0, blue: 0)
}

public struct PassField: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var label = ""
    public var value = ""
    public var kind: FieldKind = .text
    public var alignment: FieldAlignment = .natural
    public var date = Date()
    public var showsTime = true
    public var currencyCode = "USD"
    /// Lock screen text when the value changes on an update. Use %@ for the new value.
    public var changeMessage = ""

    public init(label: String = "", value: String = "") {
        self.label = label
        self.value = value
    }
}

public struct PassBarcode: Codable, Hashable, Sendable {
    public var format: BarcodeFormat = .qr
    public var message = ""
    public var altText = ""

    public init(format: BarcodeFormat = .qr, message: String = "", altText: String = "") {
        self.format = format
        self.message = message
        self.altText = altText
    }
}

public struct PassLocation: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var latitude = 0.0
    public var longitude = 0.0
    public var relevantText = ""

    public init(latitude: Double = 0, longitude: Double = 0, relevantText: String = "") {
        self.latitude = latitude
        self.longitude = longitude
        self.relevantText = relevantText
    }
}

public struct PassBeacon: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var proximityUUID = ""
    public var major: Int?
    public var minor: Int?
    public var relevantText = ""

    public init() {}
}

public struct PassNFC: Codable, Hashable, Sendable {
    public var message = ""
    public var encryptionPublicKey = ""
    public var requiresAuthentication = false

    public init() {}
}

public struct PassDesign: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var serialNumber = UUID().uuidString
    public var modified = Date()

    public var style: PassStyle = .generic
    public var transitType: TransitType = .air

    public var organizationName = "My Pass"
    public var passDescription = "Custom pass"
    public var logoText = ""

    public var backgroundColor = RGBColor(red: 0.11, green: 0.11, blue: 0.14)
    public var foregroundColor = RGBColor.white
    public var labelColor = RGBColor(red: 0.75, green: 0.75, blue: 0.8)

    public var headerFields: [PassField] = []
    public var primaryFields: [PassField] = []
    public var secondaryFields: [PassField] = []
    public var auxiliaryFields: [PassField] = []
    public var backFields: [PassField] = []

    public var barcode: PassBarcode?

    /// iOS 27 poster layout for generic passes. Optional so designs saved by older builds still load.
    public var usesPosterLayout: Bool?

    public var locations: [PassLocation] = []
    public var beacons: [PassBeacon] = []
    public var relevantDate: Date?
    public var expirationDate: Date?
    public var voided = false
    public var sharingProhibited = false
    public var groupingIdentifier = ""

    public var nfc: PassNFC?
    public var webServiceURL = ""
    public var authenticationToken = ""

    /// Source image per slot, keyed by ImageSlot.rawValue. The app renders the @1x/@2x/@3x files from these.
    public var images: [String: Data] = [:]

    public init() {}

    public var isPoster: Bool { style == .generic && usesPosterLayout == true }

    /// Image slots worth offering for this design.
    public var imageSlots: [ImageSlot] {
        isPoster ? style.supportedImages + [.background] : style.supportedImages
    }

    public var title: String {
        if !logoText.isEmpty { return logoText }
        if let first = primaryFields.first, !first.value.isEmpty { return first.value }
        return organizationName
    }
}
