import SwiftUI
import UIKit
import PassCore

extension RGBColor {
    var color: Color { Color(red: red, green: green, blue: blue) }

    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        func clamp(_ value: CGFloat) -> Double { Double(min(max(value, 0), 1)) }
        self.init(red: clamp(r), green: clamp(g), blue: clamp(b))
    }
}

extension Binding where Value == RGBColor {
    var asColor: Binding<Color> {
        Binding<Color>(get: { wrappedValue.color }, set: { wrappedValue = RGBColor($0) })
    }
}

extension Binding where Value == Date? {
    /// Splits an optional date into an on/off switch.
    var isOn: Binding<Bool> {
        Binding<Bool>(get: { wrappedValue != nil }, set: { wrappedValue = $0 ? (wrappedValue ?? Date()) : nil })
    }

    var orNow: Binding<Date> {
        Binding<Date>(get: { wrappedValue ?? Date() }, set: { wrappedValue = $0 })
    }
}

extension PassField {
    /// What the field will roughly look like in Wallet.
    var displayValue: String {
        switch kind {
        case .text, .number:
            return value
        case .date:
            return date.formatted(date: .abbreviated, time: showsTime ? .shortened : .omitted)
        case .currency:
            let cleaned = value.replacingOccurrences(of: ",", with: "")
            guard let amount = Double(cleaned), currencyCode.count == 3 else { return value }
            return amount.formatted(.currency(code: currencyCode.uppercased()))
        }
    }
}
