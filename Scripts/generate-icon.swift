import AppKit
import CoreText
import Foundation

let root = URL(
    fileURLWithPath: FileManager.default.currentDirectoryPath
)

let fontURL = root.appendingPathComponent(
    "Resources/Fonts/GeistMono-Variable.ttf"
)

CTFontManagerRegisterFontsForURL(
    fontURL as CFURL,
    .process,
    nil
)

guard let descriptors =
    CTFontManagerCreateFontDescriptorsFromURL(
        fontURL as CFURL
    ) as? [CTFontDescriptor],
    let descriptor = descriptors.first
else {
    fatalError("Geist Mono could not be loaded.")
}

let variation: [NSNumber: NSNumber] = [
    NSNumber(value: 0x77676874): NSNumber(value: 700)
]

let boldDescriptor = CTFontDescriptorCreateCopyWithAttributes(
    descriptor,
    [kCTFontVariationAttribute: variation] as CFDictionary
)

let font = CTFontCreateWithFontDescriptor(
    boldDescriptor,
    240,
    nil
)

let size = 1024

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

let context = CGContext(
    data: nil,
    width: size,
    height: size,
    bitsPerComponent: 8,
    bytesPerRow: size * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

context.setAllowsAntialiasing(true)
context.setShouldAntialias(true)

let background = CGPath(
    roundedRect: CGRect(
        x: 56,
        y: 56,
        width: 912,
        height: 912
    ),
    cornerWidth: 200,
    cornerHeight: 200,
    transform: nil
)

context.setFillColor(
    CGColor(gray: 1, alpha: 1)
)

context.addPath(background)
context.fillPath()

let attributes: [NSAttributedString.Key: Any] = [
    NSAttributedString.Key(kCTFontAttributeName as String): font,
    NSAttributedString.Key(kCTForegroundColorAttributeName as String):
        CGColor(gray: 0, alpha: 1)
]

let text = NSAttributedString(
    string: "pick.",
    attributes: attributes
)

let line = CTLineCreateWithAttributedString(text)

context.textMatrix = .identity

let bounds = CTLineGetImageBounds(line, context)

context.textPosition = CGPoint(
    x: 512 - bounds.midX,
    y: 512 - bounds.midY
)

CTLineDraw(line, context)

guard let image = context.makeImage() else {
    fatalError("Icon rendering failed.")
}

let bitmap = NSBitmapImageRep(cgImage: image)

let png = bitmap.representation(
    using: .png,
    properties: [:]
)!

let output = root.appendingPathComponent("pick-icon.png")

try png.write(to: output)

print("Icon generated: \(output.path)")
