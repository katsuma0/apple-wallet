import SwiftUI
import UIKit
import CoreImage
import PassCore

/// A close-enough drawing of the pass. Wallet has the final say on layout, but this gets you 90% there.
struct PassPreview: View {
    let design: PassDesign

    private var fg: Color { design.foregroundColor.color }
    private var label: Color { design.labelColor.color }

    private func image(_ slot: ImageSlot) -> UIImage? {
        PassImages.preview(slot, design: design)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let strip = image(.strip) {
                Color.clear
                    .frame(height: design.style == .eventTicket ? 84 : 110)
                    .overlay {
                        Image(uiImage: strip).resizable().scaledToFill()
                    }
                    .clipped()
                    .overlay(alignment: .leading) {
                        primaryRow.padding(.horizontal, 16).shadow(radius: 3)
                    }
                    .clipped()
                    .padding(.horizontal, -16)
            } else {
                HStack(alignment: .top) {
                    primaryRow
                    Spacer(minLength: 8)
                    if let thumbnail = image(.thumbnail) {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 72, maxHeight: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            fieldRow(design.secondaryFields)
            fieldRow(design.auxiliaryFields)
            Spacer(minLength: 4)
            if let footer = image(.footer) {
                Image(uiImage: footer).resizable().scaledToFit().frame(height: 14).frame(maxWidth: .infinity)
            }
            barcodeView
        }
        .padding(16)
        .frame(maxWidth: 340, minHeight: 400)
        .aspectRatio(design.isPoster ? 358.0 / 486.0 : nil, contentMode: .fit)
        .background {
            if design.isPoster {
                // Measured from a real iOS 27 poster: the photo fills the top three quarters and
                // Wallet keeps the rest as a solid footer for its own fields and barcode.
                GeometryReader { geometry in
                    ZStack(alignment: .top) {
                        (design.footerColor ?? design.backgroundColor).color
                        if let artwork = image(.background) {
                            Image(uiImage: artwork)
                                .resizable()
                                .scaledToFill()
                                .frame(width: geometry.size.width, height: geometry.size.height * 0.755, alignment: .top)
                                .clipped()
                        }
                    }
                }
            } else {
                ZStack {
                    design.backgroundColor.color
                    if image(.strip) == nil, let background = image(.background) {
                        Image(uiImage: background).resizable().scaledToFill().blur(radius: 14).opacity(0.85)
                    }
                }
            }
        }
        .clipShape(PassShape(style: design.style))
        .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            if let logo = image(.logo) {
                Image(uiImage: logo).resizable().scaledToFit().frame(maxWidth: 110, maxHeight: 34)
            }
            if !design.logoText.isEmpty {
                Text(design.logoText).font(.headline).foregroundStyle(fg).lineLimit(1)
            }
            Spacer(minLength: 8)
            ForEach(design.headerFields.prefix(3)) { field in
                VStack(alignment: .trailing, spacing: 1) {
                    Text(field.label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(label)
                    Text(field.displayValue).font(.callout).foregroundStyle(fg)
                }
                .lineLimit(1)
            }
        }
        .frame(minHeight: 34)
    }

    @ViewBuilder
    private var primaryRow: some View {
        if design.style == .boardingPass {
            HStack(alignment: .bottom) {
                if let from = design.primaryFields.first { bigField(from, alignment: .leading) }
                Spacer()
                Image(systemName: transitSymbol).font(.title2).foregroundStyle(label)
                Spacer()
                if design.primaryFields.count > 1 { bigField(design.primaryFields[1], alignment: .trailing) }
            }
        } else if let field = design.primaryFields.first {
            bigField(field, alignment: .leading)
        }
    }

    private var transitSymbol: String {
        switch design.transitType {
        case .air: return "airplane"
        case .boat: return "ferry"
        case .bus: return "bus"
        case .train: return "tram"
        case .generic: return "arrow.right"
        }
    }

    private func bigField(_ field: PassField, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            Text(field.label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(label)
            Text(field.displayValue).font(.system(size: 30, weight: .light)).foregroundStyle(fg)
                .minimumScaleFactor(0.5)
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private func fieldRow(_ fields: [PassField]) -> some View {
        if !fields.isEmpty {
            HStack(alignment: .top, spacing: 12) {
                ForEach(fields.prefix(4)) { field in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(field.label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(label)
                        Text(field.displayValue).font(.subheadline).foregroundStyle(fg)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private var barcodeView: some View {
        if let barcode = design.barcode, !barcode.message.isEmpty, let code = BarcodeRenderer.image(for: barcode) {
            let square = barcode.format == .qr || barcode.format == .aztec
            VStack(spacing: 4) {
                Image(uiImage: code)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: square ? 130 : 250, maxHeight: square ? 130 : 64)
                if !barcode.altText.isEmpty {
                    Text(barcode.altText).font(.caption).foregroundStyle(.black)
                }
            }
            .padding(10)
            .background(.white, in: RoundedRectangle(cornerRadius: 8))
            .frame(maxWidth: .infinity)
        }
    }
}

/// The outline Wallet gives each style. You don't get to pick it separately. The style decides.
struct PassShape: Shape {
    let style: PassStyle

    func path(in rect: CGRect) -> Path {
        switch style {
        case .coupon:
            // Torn, perforated edges along the top and bottom.
            let depth: CGFloat = 5
            let teeth = max(8, Int(rect.width / 9))
            let step = rect.width / CGFloat(teeth)
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + depth))
            for tooth in 0..<teeth {
                let x = rect.minX + CGFloat(tooth) * step
                path.addLine(to: CGPoint(x: x + step / 2, y: rect.minY))
                path.addLine(to: CGPoint(x: x + step, y: rect.minY + depth))
            }
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
            for tooth in 0..<teeth {
                let x = rect.maxX - CGFloat(tooth) * step
                path.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY))
                path.addLine(to: CGPoint(x: x - step, y: rect.maxY - depth))
            }
            path.closeSubpath()
            return path
        case .eventTicket:
            // A half-circle bite out of the top edge.
            let radius: CGFloat = 12
            let card = Path(roundedRect: rect, cornerRadius: 14)
            let bite = Path(ellipseIn: CGRect(x: rect.midX - radius, y: rect.minY - radius, width: radius * 2, height: radius * 2))
            return card.subtracting(bite)
        case .boardingPass:
            // Small notches on both sides, like a tear-off stub.
            let radius: CGFloat = 5
            let y = rect.minY + rect.height * 0.25
            var path = Path(roundedRect: rect, cornerRadius: 14)
            for x in [rect.minX, rect.maxX] {
                path = path.subtracting(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)))
            }
            return path
        case .generic, .storeCard:
            return Path(roundedRect: rect, cornerRadius: 14)
        }
    }
}

enum BarcodeRenderer {
    private static let context = CIContext()

    static func image(for barcode: PassBarcode) -> UIImage? {
        let filterName: String
        let encoding: String.Encoding
        switch barcode.format {
        case .qr: filterName = "CIQRCodeGenerator"; encoding = .utf8
        case .pdf417: filterName = "CIPDF417BarcodeGenerator"; encoding = .isoLatin1
        case .aztec: filterName = "CIAztecCodeGenerator"; encoding = .isoLatin1
        // iOS can't draw Codabar outside Wallet, so the preview borrows Code 128 bars for it.
        case .code128, .codabar: filterName = "CICode128BarcodeGenerator"; encoding = .ascii
        }
        guard let data = barcode.message.data(using: encoding) ?? barcode.message.data(using: .utf8),
              let filter = CIFilter(name: filterName) else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 6, y: 6)),
              let cgImage = context.createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
