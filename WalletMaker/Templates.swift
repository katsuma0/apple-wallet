import Foundation
import PassCore

/// Starting points so you're not staring at a blank card.
struct PassTemplate: Identifiable {
    let id = UUID()
    let name: String
    let blurb: String
    let symbol: String
    let make: () -> PassDesign

    var isPhoto: Bool { ["Photo Card", "Photo Ticket", "Photo Poster", "Design Your Own"].contains(name) }

    /// The template's own background color, for its tile in the picker.
    var tint: RGBColor { make().backgroundColor }

    static let all: [PassTemplate] = [
        PassTemplate(name: "Photo Card", blurb: "Just a photo in your Wallet. No reason needed.", symbol: "photo") {
            var design = PassDesign()
            design.style = .storeCard
            design.organizationName = "Photo"
            design.passDescription = "Photo card"
            design.backgroundColor = .black
            return design
        },
        PassTemplate(name: "Photo Ticket", blurb: "Blurred photo across the card, sharp copy in the corner.", symbol: "photo.on.rectangle") {
            var design = PassDesign()
            design.style = .eventTicket
            design.organizationName = "Photo"
            design.passDescription = "Photo ticket"
            design.primaryFields = [PassField(label: "", value: "Good times")]
            return design
        },
        PassTemplate(name: "Photo Poster", blurb: "A big photo over most of the card, using the new iOS 27 poster look.", symbol: "photo.artframe") {
            var design = PassDesign()
            design.style = .generic
            design.usesPosterLayout = true
            design.organizationName = "Photo"
            design.passDescription = "Photo poster"
            design.backgroundColor = .black
            return design
        },
        PassTemplate(name: "Design Your Own", blurb: "A blank poster with no Wallet text on it. Open the canvas and put anything anywhere.", symbol: "scribble.variable") {
            var design = PassDesign()
            design.style = .generic
            design.usesPosterLayout = true
            design.organizationName = "Custom"
            design.passDescription = "Custom card"
            design.backgroundColor = RGBColor(red: 0.95, green: 0.55, blue: 0.7)
            design.foregroundColor = .white
            var canvas = CanvasDesign()
            canvas.background = design.backgroundColor
            var title = CanvasLayer(kind: .text)
            title.text = "Your text"
            title.y = 0.4
            title.rotation = -8
            canvas.layers = [title]
            design.canvases = [ImageSlot.background.rawValue: canvas]
            return design
        },
        PassTemplate(name: "Blank", blurb: "Start from nothing.", symbol: "rectangle.portrait") {
            PassDesign()
        },
        PassTemplate(name: "Loyalty Card", blurb: "Scan your plastic card's barcode and ditch it.", symbol: "creditcard") {
            var design = PassDesign()
            design.style = .storeCard
            design.organizationName = "My Store"
            design.passDescription = "Loyalty card"
            design.logoText = "My Store"
            design.backgroundColor = RGBColor(red: 0.07, green: 0.33, blue: 0.3)
            design.primaryFields = [PassField(label: "MEMBER", value: "Your Name")]
            design.secondaryFields = [PassField(label: "MEMBER NO.", value: "0000 0000")]
            design.barcode = PassBarcode(format: .code128, message: "00000000", altText: "0000 0000")
            return design
        },
        PassTemplate(name: "Membership", blurb: "Gym, library, club. Photo on the side.", symbol: "person.text.rectangle") {
            var design = PassDesign()
            design.style = .generic
            design.organizationName = "My Gym"
            design.passDescription = "Membership card"
            design.logoText = "My Gym"
            design.backgroundColor = RGBColor(red: 0.1, green: 0.1, blue: 0.12)
            design.primaryFields = [PassField(label: "MEMBER", value: "Your Name")]
            design.secondaryFields = [PassField(label: "PLAN", value: "Annual")]
            design.auxiliaryFields = [PassField(label: "ID", value: "123456")]
            design.barcode = PassBarcode(format: .qr, message: "123456", altText: "123456")
            return design
        },
        PassTemplate(name: "Event Ticket", blurb: "Concerts, movies, anything with a door.", symbol: "ticket") {
            var design = PassDesign()
            design.style = .eventTicket
            design.organizationName = "My Event"
            design.passDescription = "Event ticket"
            design.logoText = "Live Tonight"
            design.backgroundColor = RGBColor(red: 0.35, green: 0.1, blue: 0.4)
            design.primaryFields = [PassField(label: "EVENT", value: "The Big Show")]
            var when = PassField(label: "DOORS", value: "")
            when.kind = .date
            design.secondaryFields = [when, PassField(label: "VENUE", value: "Main Hall")]
            design.auxiliaryFields = [PassField(label: "SEAT", value: "A12")]
            design.barcode = PassBarcode(format: .qr, message: "TICKET-0001")
            return design
        },
        PassTemplate(name: "Boarding Pass", blurb: "Flights, trains, buses, boats.", symbol: "airplane") {
            var design = PassDesign()
            design.style = .boardingPass
            design.transitType = .air
            design.organizationName = "My Airline"
            design.passDescription = "Boarding pass"
            design.logoText = "My Airline"
            design.backgroundColor = RGBColor(red: 0.05, green: 0.2, blue: 0.45)
            design.headerFields = [PassField(label: "GATE", value: "23")]
            design.primaryFields = [PassField(label: "TOKYO", value: "HND"), PassField(label: "NEW YORK", value: "JFK")]
            design.secondaryFields = [PassField(label: "PASSENGER", value: "Your Name")]
            design.auxiliaryFields = [PassField(label: "FLIGHT", value: "XX 123"), PassField(label: "SEAT", value: "14A")]
            design.barcode = PassBarcode(format: .pdf417, message: "M1NAME/YOUR EXXXXXX HNDJFKXX 0123")
            return design
        },
        PassTemplate(name: "Coupon", blurb: "A deal with an expiry date.", symbol: "tag") {
            var design = PassDesign()
            design.style = .coupon
            design.organizationName = "My Shop"
            design.passDescription = "Coupon"
            design.logoText = "My Shop"
            design.backgroundColor = RGBColor(red: 0.8, green: 0.25, blue: 0.15)
            design.primaryFields = [PassField(label: "ON EVERYTHING", value: "20% off")]
            design.barcode = PassBarcode(format: .qr, message: "SAVE20")
            return design
        },
        PassTemplate(name: "Contact Card", blurb: "A QR code that drops your details into someone's phone.", symbol: "person.crop.square") {
            var design = PassDesign()
            design.style = .generic
            design.organizationName = "Contact"
            design.passDescription = "Contact card"
            design.logoText = "Say hi"
            design.primaryFields = [PassField(label: "NAME", value: "Your Name")]
            design.secondaryFields = [PassField(label: "PHONE", value: "+1 555 0100")]
            design.barcode = PassBarcode(
                format: .qr,
                message: "BEGIN:VCARD\nVERSION:3.0\nFN:Your Name\nTEL:+15550100\nEMAIL:you@example.com\nEND:VCARD"
            )
            return design
        },
        PassTemplate(name: "Wi-Fi", blurb: "Guests scan it and they're on your network.", symbol: "wifi") {
            var design = PassDesign()
            design.style = .generic
            design.organizationName = "Wi-Fi"
            design.passDescription = "Wi-Fi login"
            design.logoText = "Home Wi-Fi"
            design.backgroundColor = RGBColor(red: 0.1, green: 0.3, blue: 0.6)
            design.primaryFields = [PassField(label: "NETWORK", value: "MyNetwork")]
            design.secondaryFields = [PassField(label: "PASSWORD", value: "change-me")]
            design.barcode = PassBarcode(format: .qr, message: "WIFI:T:WPA;S:MyNetwork;P:change-me;;")
            return design
        }
    ]
}
