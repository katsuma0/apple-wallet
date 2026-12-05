import Foundation

public enum PassJSON {
    /// Builds the pass.json payload Wallet reads. Empty stuff gets left out so Wallet doesn't choke on blanks.
    public static func dictionary(for design: PassDesign, passTypeIdentifier: String, teamIdentifier: String) -> [String: Any] {
        var json: [String: Any] = [
            "formatVersion": 1,
            "passTypeIdentifier": passTypeIdentifier,
            "teamIdentifier": teamIdentifier,
            "serialNumber": design.serialNumber,
            "organizationName": design.organizationName.isEmpty ? "Pass" : design.organizationName,
            "description": design.passDescription.isEmpty ? "Pass" : design.passDescription,
            "backgroundColor": design.backgroundColor.cssString,
            "foregroundColor": design.foregroundColor.cssString,
            "labelColor": design.labelColor.cssString
        ]

        if !design.logoText.isEmpty { json["logoText"] = design.logoText }

        if let barcode = design.barcode, !barcode.message.isEmpty {
            var entry: [String: Any] = [
                "format": barcode.format.rawValue,
                "message": barcode.message,
                "messageEncoding": barcode.message.canBeConverted(to: .isoLatin1) ? "iso-8859-1" : "utf-8"
            ]
            if !barcode.altText.isEmpty { entry["altText"] = barcode.altText }
            if barcode.format == .codabar {
                // Only iOS 27 draws Codabar, so everything older gets the same digits as Code 128.
                var fallback = entry
                fallback["format"] = BarcodeFormat.code128.rawValue
                json["barcodes"] = [entry, fallback]
                json["barcode"] = fallback
            } else {
                json["barcodes"] = [entry]
                json["barcode"] = entry
            }
        }

        let locations = design.locations.prefix(10).map { location -> [String: Any] in
            var entry: [String: Any] = ["latitude": location.latitude, "longitude": location.longitude]
            if !location.relevantText.isEmpty { entry["relevantText"] = location.relevantText }
            return entry
        }
        if !locations.isEmpty { json["locations"] = Array(locations) }

        let beacons = design.beacons.prefix(10).compactMap { beacon -> [String: Any]? in
            guard UUID(uuidString: beacon.proximityUUID) != nil else { return nil }
            var entry: [String: Any] = ["proximityUUID": beacon.proximityUUID.uppercased()]
            if let major = beacon.major { entry["major"] = major }
            if let minor = beacon.minor { entry["minor"] = minor }
            if !beacon.relevantText.isEmpty { entry["relevantText"] = beacon.relevantText }
            return entry
        }
        if !beacons.isEmpty { json["beacons"] = Array(beacons) }

        if let date = design.relevantDate { json["relevantDate"] = isoString(date) }
        if let date = design.expirationDate { json["expirationDate"] = isoString(date) }
        if design.voided { json["voided"] = true }
        if design.sharingProhibited { json["sharingProhibited"] = true }

        if !design.groupingIdentifier.isEmpty, design.style == .eventTicket || design.style == .boardingPass {
            json["groupingIdentifier"] = design.groupingIdentifier
        }

        if let nfc = design.nfc, !nfc.message.isEmpty, !nfc.encryptionPublicKey.isEmpty {
            var entry: [String: Any] = [
                "message": String(nfc.message.prefix(64)),
                "encryptionPublicKey": nfc.encryptionPublicKey
            ]
            if nfc.requiresAuthentication { entry["requiresAuthentication"] = true }
            json["nfc"] = entry
        }

        let actions = (design.featuredActions ?? [])
            .filter { !$0.url.trimmingCharacters(in: .whitespaces).isEmpty }
            .prefix(2)
            .map { action -> [String: Any] in
                ["identifier": action.id.uuidString, "type": action.type, "url": action.url.trimmingCharacters(in: .whitespaces)]
            }
        if !actions.isEmpty { json["featuredActions"] = Array(actions) }

        if design.webServiceURL.lowercased().hasPrefix("https://"), design.authenticationToken.count >= 16 {
            json["webServiceURL"] = design.webServiceURL
            json["authenticationToken"] = design.authenticationToken
        }

        var body: [String: Any] = [:]
        let groups: [(String, String, [PassField], Bool)] = [
            ("headerFields", "header", design.headerFields, true),
            ("primaryFields", "primary", design.primaryFields, false),
            ("secondaryFields", "secondary", design.secondaryFields, true),
            ("auxiliaryFields", "auxiliary", design.auxiliaryFields, true),
            ("backFields", "back", design.backFields, false)
        ]
        for (key, prefix, fields, allowsAlignment) in groups {
            let encoded = fields.enumerated().map { index, field in
                fieldDictionary(field, key: "\(prefix)\(index)", allowsAlignment: allowsAlignment, isBack: prefix == "back")
            }
            if !encoded.isEmpty { body[key] = encoded }
        }
        if design.style == .boardingPass { body["transitType"] = design.transitType.rawValue }
        json[design.style.rawValue] = body

        // iOS 27 picks posterGeneric when it's there. Older systems fall back to the generic block above.
        if design.isPoster {
            var poster: [String: Any] = [:]
            let posterGroups: [(String, String, [PassField], Bool)] = [
                ("headerFields", "header", Array(design.headerFields.prefix(1)), false),
                ("primaryFields", "primary", Array((design.primaryFields + design.secondaryFields).prefix(4)), false),
                ("footerFields", "footer", Array(design.auxiliaryFields.prefix(2)), false),
                ("backFields", "back", design.backFields, true)
            ]
            for (key, prefix, fields, isBack) in posterGroups {
                let encoded = fields.enumerated().map { index, field in
                    fieldDictionary(field, key: "\(prefix)\(index)", allowsAlignment: false, isBack: isBack)
                }
                if !encoded.isEmpty { poster[key] = encoded }
            }
            json["posterGeneric"] = poster
            // Poster event tickets take this key for the footer strip. Whether poster generic honors it is unconfirmed.
            json["footerBackgroundColor"] = design.transparentFooter == true
                ? "rgba(0, 0, 0, 0)"
                : design.backgroundColor.cssString
        }

        return json
    }

    public static func data(for design: PassDesign, passTypeIdentifier: String, teamIdentifier: String) throws -> Data {
        let dict = dictionary(for: design, passTypeIdentifier: passTypeIdentifier, teamIdentifier: teamIdentifier)
        return try JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys, .prettyPrinted])
    }

    static func fieldDictionary(_ field: PassField, key: String, allowsAlignment: Bool, isBack: Bool) -> [String: Any] {
        var entry: [String: Any] = ["key": key]
        if !field.label.isEmpty { entry["label"] = field.label }

        switch field.kind {
        case .text:
            entry["value"] = field.value
        case .date:
            entry["value"] = isoString(field.date)
            entry["dateStyle"] = "PKDateStyleMedium"
            entry["timeStyle"] = field.showsTime ? "PKDateStyleShort" : "PKDateStyleNone"
        case .number:
            if let number = parseNumber(field.value) {
                entry["value"] = number
                entry["numberStyle"] = "PKNumberStyleDecimal"
            } else {
                entry["value"] = field.value
            }
        case .currency:
            if let number = parseNumber(field.value), field.currencyCode.count == 3 {
                entry["value"] = number
                entry["currencyCode"] = field.currencyCode.uppercased()
            } else {
                entry["value"] = field.value
            }
        }

        if allowsAlignment, field.alignment != .natural { entry["textAlignment"] = field.alignment.rawValue }
        if !field.changeMessage.isEmpty { entry["changeMessage"] = field.changeMessage }
        if isBack {
            entry["dataDetectorTypes"] = [
                "PKDataDetectorTypePhoneNumber", "PKDataDetectorTypeLink",
                "PKDataDetectorTypeAddress", "PKDataDetectorTypeCalendarEvent"
            ]
        }
        return entry
    }

    static func parseNumber(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        guard let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }

    static func isoString(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: date)
    }
}
