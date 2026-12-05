import UIKit
import CoreImage
import PassCore

/// Turns the photos you picked into the exact PNG files Wallet looks for, and into what the preview shows.
enum PassImages {
    enum Mode { case fill, fit }

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()
    private static let ciContext = CIContext()

    /// Plain 8-bit sRGB output. Left to itself, an iPhone renders camera photos as 16-bit wide-color PNGs,
    /// and Wallet throws out any pass that contains one.
    static func standardFormat(opaque: Bool = false, wideColor: Bool = false) -> UIGraphicsImageRendererFormat {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        format.preferredRange = wideColor ? .extended : .standard
        return format
    }

    /// Test renders for the poster self-check.
    static func testRender(_ data: Data, pixels: CGSize, opaque: Bool = false, wideColor: Bool = false) -> Data? {
        guard let image = sourceImage(data) else { return nil }
        let format = standardFormat(opaque: opaque, wideColor: wideColor)
        return UIGraphicsImageRenderer(size: pixels, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: pixels))
        }.pngData()
    }

    // MARK: Layout

    static func layout(for slot: ImageSlot, design: PassDesign) -> (size: CGSize, mode: Mode) {
        // Apple's guidelines: poster artwork is 358 by 448 points.
        if design.isPoster, slot == .background { return (CGSize(width: 358, height: 448), .fill) }
        switch slot {
        case .icon: return (CGSize(width: 29, height: 29), .fill)
        case .logo: return (CGSize(width: 160, height: 50), .fit)
        case .strip: return (CGSize(width: 375, height: design.style == .eventTicket ? 98 : 144), .fill)
        case .thumbnail:
            // Untouched thumbnails keep their shape. Once you've framed one in the editor it becomes a square crop.
            let framed = design.imageEdits?[slot.rawValue] != nil
            return (CGSize(width: 90, height: 90), framed ? .fill : .fit)
        case .background: return (CGSize(width: 180, height: 220), .fill)
        case .footer: return (CGSize(width: 286, height: 15), .fit)
        }
    }

    /// Slots where zooming and dragging the photo makes sense.
    static func isEditable(_ slot: ImageSlot) -> Bool {
        slot == .icon || slot == .strip || slot == .thumbnail || slot == .background
    }

    // MARK: Output

    static func files(for design: PassDesign) -> [String: Data] {
        var files: [String: Data] = [:]
        var slots = design.imageSlots
        // On event tickets a strip wins and Wallet drops the background and thumbnail.
        if design.style == .eventTicket, design.images[ImageSlot.strip.rawValue] != nil {
            slots.removeAll { $0 == .background || $0 == .thumbnail }
        }

        for slot in slots {
            let source: UIImage
            var edit = design.imageEdits?[slot.rawValue] ?? ImageEdit()
            if let data = design.images[slot.rawValue], let image = sourceImage(data) {
                source = adjusted(image, data: data, edit: edit)
            } else if slot == .icon {
                source = placeholderIcon(for: design)
                edit = ImageEdit()
            } else {
                continue
            }
            let layout = layout(for: slot, design: design)
            // Posters read their full-card photo from artwork.png, not background.png.
            let name = (design.isPoster && slot == .background) ? "artwork" : slot.rawValue
            for scale in 1...3 {
                let suffix = scale == 1 ? "" : "@\(scale)x"
                var rendered = render(source, points: layout.size, mode: layout.mode, scale: CGFloat(scale), edit: edit)
                if wantsFade(slot, design) { rendered = faded(rendered, to: design.footerColor ?? design.backgroundColor) }
                files["\(name)\(suffix).png"] = rendered.pngData()
                // Posters also want their logo under a second name, at most 126 by 30 points.
                if design.isPoster, slot == .logo {
                    let small = render(source, points: CGSize(width: 126, height: 30), mode: .fit, scale: CGFloat(scale), edit: edit)
                    files["primaryLogo\(suffix).png"] = small.pngData()
                }
            }
        }
        return files
    }

    /// The slot exactly as it will be cut for Wallet. The preview and the photo editor both draw this.
    static func preview(_ slot: ImageSlot, design: PassDesign) -> UIImage? {
        guard design.imageSlots.contains(slot), let data = design.images[slot.rawValue] else { return nil }
        let edit = design.imageEdits?[slot.rawValue] ?? ImageEdit()
        let layout = layout(for: slot, design: design)
        let fade = wantsFade(slot, design)
        let fadeColor = design.footerColor ?? design.backgroundColor
        let fadeKey = fade ? fadeColor.cssString : "nofade"
        let key = "\(fingerprint(data))-\(slot.rawValue)-\(layout.size.width)x\(layout.size.height)-\(layout.mode)-\(edit.zoom)-\(edit.offsetX)-\(edit.offsetY)-\(edit.brightness)-\(edit.saturation)-\(fadeKey)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = sourceImage(data) else { return nil }
        var rendered = render(adjusted(image, data: data, edit: edit), points: layout.size, mode: layout.mode, scale: 2, edit: edit)
        if fade { rendered = faded(rendered, to: fadeColor) }
        cache.setObject(rendered, forKey: key)
        return rendered
    }

    static func sourceImage(_ data: Data) -> UIImage? {
        let key = "src-\(fingerprint(data))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }

    /// Shrinks a freshly picked photo so saved designs stay small. Also bakes in the photo's rotation.
    static func normalized(_ data: Data, maxDimension: CGFloat = 1280) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        let ratio = min(1, maxDimension / max(longest, 1))
        let target = CGSize(width: max(1, image.size.width * ratio), height: max(1, image.size.height * ratio))
        let format = standardFormat()
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }.pngData()
    }

    // MARK: Colors

    /// Background, text and label colors that suit a photo.
    static func palette(from data: Data) -> (background: RGBColor, foreground: RGBColor, label: RGBColor)? {
        guard let cgImage = sourceImage(data)?.cgImage, let background = average(cgImage) else { return nil }
        let luminance = 0.299 * background.red + 0.587 * background.green + 0.114 * background.blue
        let foreground = luminance < 0.6 ? RGBColor.white : RGBColor(red: 0.08, green: 0.08, blue: 0.1)
        func mix(_ a: Double, _ b: Double) -> Double { a * 0.68 + b * 0.32 }
        let label = RGBColor(
            red: mix(foreground.red, background.red),
            green: mix(foreground.green, background.green),
            blue: mix(foreground.blue, background.blue)
        )
        return (background, foreground, label)
    }

    private static func average(_ cgImage: CGImage) -> RGBColor? {
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }

        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            red += Double(pixels[index]) / 255
            green += Double(pixels[index + 1]) / 255
            blue += Double(pixels[index + 2]) / 255
            weight += Double(pixels[index + 3]) / 255
        }
        guard weight > 0.5 else { return nil }
        // Channels are premultiplied, so dividing by total alpha gives the true average of the visible pixels.
        return RGBColor(red: min(red / weight, 1), green: min(green / weight, 1), blue: min(blue / weight, 1))
    }

    // MARK: Poster footer

    /// Where Wallet's footer starts, as a share of the poster photo's height. Measured on iOS 27.
    private static let footerLine: CGFloat = 0.818

    private static func wantsFade(_ slot: ImageSlot, _ design: PassDesign) -> Bool {
        design.isPoster && slot == .background && design.fadeIntoFooter == true
    }

    /// The color of the photo right where the footer begins, so the footer can pick up where the photo leaves off.
    static func posterFooterColor(for design: PassDesign) -> RGBColor? {
        let slot = ImageSlot.background
        guard design.isPoster, let data = design.images[slot.rawValue], let image = sourceImage(data) else { return nil }
        let edit = design.imageEdits?[slot.rawValue] ?? ImageEdit()
        let layout = layout(for: slot, design: design)
        let rendered = render(adjusted(image, data: data, edit: edit), points: layout.size, mode: layout.mode, scale: 1, edit: edit)
        guard let cgImage = rendered.cgImage else { return nil }
        let height = CGFloat(cgImage.height)
        let band = CGRect(x: 0, y: height * (footerLine - 0.06), width: CGFloat(cgImage.width), height: height * 0.06)
        guard let strip = cgImage.cropping(to: band) else { return nil }
        return average(strip)
    }

    /// Melts the lower part of the photo into the footer color.
    private static func faded(_ image: UIImage, to color: RGBColor) -> UIImage {
        let size = image.size
        return UIGraphicsImageRenderer(size: size, format: standardFormat()).image { context in
            image.draw(in: CGRect(origin: .zero, size: size))
            let solid = UIColor(color)
            let colors = [solid.withAlphaComponent(0).cgColor, solid.cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: size.height * (footerLine - 0.22)),
                end: CGPoint(x: 0, y: size.height * (footerLine - 0.005)),
                options: [.drawsAfterEndLocation]
            )
        }
    }

    // MARK: Drawing

    private static func adjusted(_ image: UIImage, data: Data, edit: ImageEdit) -> UIImage {
        guard edit.brightness != 0 || edit.saturation != 1, let cgImage = image.cgImage else { return image }
        let key = "adj-\(fingerprint(data))-\(edit.brightness)-\(edit.saturation)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let filter = CIFilter(name: "CIColorControls") else { return image }
        filter.setValue(CIImage(cgImage: cgImage), forKey: kCIInputImageKey)
        filter.setValue(edit.brightness, forKey: kCIInputBrightnessKey)
        filter.setValue(edit.saturation, forKey: kCIInputSaturationKey)
        guard let output = filter.outputImage,
              let result = ciContext.createCGImage(output, from: output.extent) else { return image }
        let finished = UIImage(cgImage: result)
        cache.setObject(finished, forKey: key)
        return finished
    }

    private static func render(_ image: UIImage, points: CGSize, mode: Mode, scale: CGFloat, edit: ImageEdit) -> UIImage {
        let box = CGSize(width: points.width * scale, height: points.height * scale)
        let imageSize = CGSize(width: max(image.size.width, 1), height: max(image.size.height, 1))
        let format = standardFormat()

        switch mode {
        case .fill:
            let ratio = max(box.width / imageSize.width, box.height / imageSize.height) * CGFloat(max(edit.zoom, 1))
            let drawn = CGSize(width: imageSize.width * ratio, height: imageSize.height * ratio)
            let spill = CGSize(width: drawn.width - box.width, height: drawn.height - box.height)
            let origin = CGPoint(
                x: -spill.width / 2 + CGFloat(edit.offsetX) * spill.width / 2,
                y: -spill.height / 2 + CGFloat(edit.offsetY) * spill.height / 2
            )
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

    /// How far the photo spills past its slot, in slot points. The editor uses this to turn drags into offsets.
    static func spill(for slot: ImageSlot, design: PassDesign) -> CGSize {
        guard let data = design.images[slot.rawValue], let image = sourceImage(data) else { return .zero }
        let box = layout(for: slot, design: design).size
        let zoom = CGFloat(max(design.imageEdits?[slot.rawValue]?.zoom ?? 1, 1))
        let ratio = max(box.width / max(image.size.width, 1), box.height / max(image.size.height, 1)) * zoom
        return CGSize(width: image.size.width * ratio - box.width, height: image.size.height * ratio - box.height)
    }

    /// Cheap identity for a blob: its length plus a sample of bytes spread across it.
    private static func fingerprint(_ data: Data) -> String {
        var hash: UInt64 = 1469598103934665603
        let step = max(1, data.count / 512)
        data.withUnsafeBytes { buffer in
            var index = 0
            while index < buffer.count {
                hash = (hash ^ UInt64(buffer[index])) &* 1099511628211
                index += step
            }
        }
        return "\(data.count)-\(hash)"
    }

    private static func placeholderIcon(for design: PassDesign) -> UIImage {
        let size = CGSize(width: 174, height: 174)
        let format = standardFormat()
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
