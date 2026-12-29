import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Draws the pictures in docs/module/pet.md from the pets' own files, so they never show an old drawing:
/// a moving picture for each action, and one frame as shape, colour letters and result.
/// Run with `bash Tests/run.sh PetImages`; set BOUGHMATE_DOC_IMAGES to choose the output folder.
@main
enum PetImages {
    private static let tile = CGColor(srgbRed: 0.10, green: 0.11, blue: 0.15, alpha: 1)
    /// The pets whose every action is shown. The others appear once, in the cast.
    private static let shownInFull = ["snowSparrow", "waddlePenguin", "chubbyCat"]

    @MainActor
    static func main() throws {
        let images = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BOUGHMATE_DOC_IMAGES"] ?? "docs/images")
        let output = images.appendingPathComponent("pets")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: "Resources/Pets"), includingPropertiesForKeys: nil)
        for file in files.filter({ $0.pathExtension == "json" }) {
            let pet = try JSONDecoder().decode(NotchPetDefinition.self, from: Data(contentsOf: file))
            for pose in shownInFull.contains(pet.id) ? NotchPetPose.allCases : [.idle] {
                guard let motion = pet.motion(pose), let colors = motion.colors else { throw CocoaError(.fileReadCorruptFile) }
                // Actions that play once rest on their last frame, so the loop does not look endless.
                let playsOnce = pose == .poke || pose == .cheer
                try writeMovie(colors.map { sprite($0, pet: pet) }, interval: motion.interval(for: pose), rest: playsOnce ? 0.9 : 0,
                               to: output.appendingPathComponent("\(pet.id)-\(pose.rawValue).gif"))
            }
            if pet.id == "snowSparrow", let motion = pet.motion(.idle), let colors = motion.colors?.first, let frame = motion.frames.first {
                for (name, titles) in [("frames-and-colors", ["frames：畫形狀", "colors：填顏色代號", "畫出來的樣子"]),
                                       ("frames-and-colors-en", ["frames: the shape", "colors: a key per pixel", "The result"])] {
                    try writePNG(diagram(frame: frame, colors: colors, titles: titles, pet: pet), to: output.appendingPathComponent(name + ".png"))
                }
            }
        }
        print("wrote \(try FileManager.default.contentsOfDirectory(atPath: output.path).count) pictures of pets")
    }

    private static func canvas(_ width: Int, _ height: Int) -> CGContext {
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        return context
    }

    private static func sprite(_ rows: [String], pet: NotchPetDefinition) -> CGImage {
        let pixel = 120 / pet.size, side = 144, inset = (side - pixel * pet.size) / 2
        let context = canvas(side, side)
        context.setFillColor(tile)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        for (y, row) in rows.enumerated() {
            for (x, letter) in row.enumerated() {
                guard let color = pet.palette[letter] else { continue }
                context.setFillColor(NSColor(color).cgColor)
                context.fill(CGRect(x: inset + x * pixel, y: inset + y * pixel, width: pixel, height: pixel))
            }
        }
        return context.makeImage()!
    }

    /// The same frame three times: its shape, the letter in every pixel, and what those draw.
    @MainActor
    private static func diagram(frame: [String], colors: [String], titles: [String], pet: NotchPetDefinition) -> CGImage {
        let cell = 30, gap = 40, top = 64, edge = 24
        let drawn = colors.enumerated().flatMap { y, row in row.enumerated().filter { $0.element != "." }.map { (x: $0.offset, y: y) } }
        let left = drawn.map(\.x).min()!, right = drawn.map(\.x).max()!, first = drawn.map(\.y).min()!, last = drawn.map(\.y).max()!
        let panel = CGSize(width: (right - left + 1) * cell, height: (last - first + 1) * cell)
        let context = canvas(edge * 2 + Int(panel.width) * 3 + gap * 2, top + Int(panel.height) + edge)
        context.setFillColor(tile)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        func write(_ text: String, font: NSFont, color: NSColor, centredIn box: CGRect) {
            let line = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            let size = line.size()
            line.draw(at: CGPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
        }
        for (index, title) in titles.enumerated() {
            let x0 = CGFloat(edge) + CGFloat(index) * (panel.width + CGFloat(gap))
            write(title, font: .systemFont(ofSize: 24, weight: .semibold), color: .white, centredIn: CGRect(x: x0, y: 0, width: panel.width, height: CGFloat(top)))
            for y in first...last {
                for x in left...right {
                    let box = CGRect(x: x0 + CGFloat((x - left) * cell), y: CGFloat(top + (y - first) * cell), width: CGFloat(cell), height: CGFloat(cell))
                    let shape = Array(frame[y])[x], letter = Array(colors[y])[x]
                    let color = pet.palette[letter].map { NSColor($0).usingColorSpace(.sRGB)! }
                    let fill: NSColor? = index == 0 ? (shape == "#" ? .white : nil) : color
                    if index < 2 || fill != nil {
                        context.setFillColor((fill ?? NSColor(white: 1, alpha: 0.05)).cgColor)
                        context.fill(index < 2 ? box.insetBy(dx: 1, dy: 1) : box)
                    }
                    if index == 1, let color {
                        let isLight = 0.3 * color.redComponent + 0.59 * color.greenComponent + 0.11 * color.blueComponent > 0.5
                        write(String(letter), font: .monospacedSystemFont(ofSize: 18, weight: .bold), color: isLight ? .black : .white, centredIn: box)
                    }
                }
            }
        }
        return context.makeImage()!
    }

    private static func writeMovie(_ frames: [CGImage], interval: TimeInterval, rest: TimeInterval, to file: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.gif.identifier as CFString, frames.count, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for (index, frame) in frames.enumerated() {
            let delay = interval + (index == frames.count - 1 ? rest : 0)
            CGImageDestinationAddImage(destination, frame, [kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFUnclampedDelayTime: delay, kCGImagePropertyGIFDelayTime: delay]] as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func writePNG(_ image: CGImage, to file: URL) throws {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: file)
    }
}
