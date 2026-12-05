import UIKit
import PassCore

/// Turns the photos you picked into the exact PNG files Wallet looks for.
enum PassImages {
    private enum Mode { case fill, fit }

    private static func layout(for slot: ImageSlot, style: PassStyle, poster: Bool) -> (size: CGSize, mode: Mode) {
        if poster, slot == .background { return (CGSize(width: 375, height: 480), .fill) }
        switch slot {
        case .icon: return (CGSize(width: 29, height: 29), .fill)
        case .logo: return (CGSize(width: 160, height: 50), .fit)
        case .strip: return (CGSize(width: 375, height: style == .eventTicket ? 98 : 144), .fill)
        case .thumbnail: return (CGSize(width: 90, height: 90), .fit)
        case .background: return (CGSize(width: 180, height: 220), .fill)
        case .footer: return (CGSize(width: 286, height: 15), .fit)
        }
    }

    static func files(for design: PassDesign) -> [String: Data] {
        var files: [String: Data] = [:]
        var slots = design.imageSlots
        // On event tickets a strip wins and Wallet drops the background and thumbnail.
        if design.style == .eventTicket, design.images[ImageSlot.strip.rawValue] != nil {
            slots.removeAll { $0 == .background || $0 == .thumbnail }
        }

        for slot in slots {
            let source: UIImage
            if let data = design.images[slot.rawValue], let image = UIImage(data: data) {
                source = image
            } else if slot == .icon {
                source = placeholderIcon(for: design)
            } else {
                continue
            }
            let layout = layout(for: slot, style: design.style, poster: design.isPoster)
            for scale in 1...3 {
                let suffix = scale == 1 ? "" : "@\(scale)x"
                let rendered = render(source, points: layout.size, mode: layout.mode, scale: CGFloat(scale))
                files["\(slot.rawValue)\(suffix).png"] = rendered.pngData()
            }
        }
        return files
    }

    /// Shrinks a freshly picked photo so saved designs stay small.
    static func normalized(_ data: Data, maxDimension: CGFloat = 1024) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let ratio = min(1, maxDimension / max(longest, 1))
        let target = CGSize(width: max(1, image.size.width * ratio), height: max(1, image.size.height * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }.pngData()
    }

    private static func render(_ image: UIImage, points: CGSize, mode: Mode, scale: CGFloat) -> UIImage {
        let box = CGSize(width: points.width * scale, height: points.height * scale)
        let imageSize = CGSize(width: max(image.size.width, 1), height: max(image.size.height, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false

        switch mode {
        case .fill:
            let ratio = max(box.width / imageSize.width, box.height / imageSize.height)
            let drawn = CGSize(width: imageSize.width * ratio, height: imageSize.height * ratio)
            let origin = CGPoint(x: (box.width - drawn.width) / 2, y: (box.height - drawn.height) / 2)
            return UIGraphicsImageRenderer(size: box, format: format).image { _ in
                image.draw(in: CGRect(origin: origin, size: drawn))
            }
        case .fit:
            let ratio = min(box.width / imageSize.width, box.height / imageSize.height)
            let drawn = CGSize(width: max(1, (imageSize.width * ratio).rounded()), height: max(1, (imageSize.height * ratio).rounded()))
            return UIGraphicsImageRenderer(size: drawn, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: drawn))
            }
        }
    }

    private static func placeholderIcon(for design: PassDesign) -> UIImage {
        let size = CGSize(width: 174, height: 174)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor(design.backgroundColor).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 38).fill()
            let letter = String(design.title.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 100, weight: .bold),
                .foregroundColor: UIColor(design.foregroundColor)
            ]
            let text = NSAttributedString(string: letter.isEmpty ? "P" : letter, attributes: attributes)
            let bounds = text.size()
            text.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2))
        }
    }
}

extension UIColor {
    convenience init(_ color: RGBColor) {
        self.init(red: color.red, green: color.green, blue: color.blue, alpha: 1)
    }
}
