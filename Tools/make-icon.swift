// Draws the app icon: a room with a sound wave inside it.
// swift Tools/make-icon.swift Sources/Assets.xcassets/AppIcon.appiconset/icon.png
import AppKit

let size = 1024.0
let context = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    // The App Store rejects icons with transparency.
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: 1)
}

let gradient = CGGradient(colorsSpace: nil, colors: [color(0x1E9BFF), color(0x0B3FA8)] as CFArray, locations: nil)!
context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size), end: CGPoint(x: size, y: 0), options: [])

// House outline.
let house = CGMutablePath()
house.addLines(between: [
    CGPoint(x: 232, y: 220), CGPoint(x: 232, y: 560), CGPoint(x: 512, y: 804),
    CGPoint(x: 792, y: 560), CGPoint(x: 792, y: 220),
])
house.closeSubpath()
context.setStrokeColor(.white)
context.setLineWidth(60)
context.setLineJoin(.round)
context.addPath(house)
context.strokePath()

// A sound wave, tallest under the roof's peak.
let barWidth = 54.0
let spacing = 92.0
let middle = 432.0
for (index, height) in [96.0, 200, 344, 200, 96].enumerated() {
    let x = 512 + Double(index - 2) * spacing
    let bar = CGRect(x: x - barWidth / 2, y: middle - height / 2, width: barWidth, height: height)
    context.setFillColor(index == 2 ? color(0xFFD43B) : .white)
    context.addPath(CGPath(roundedRect: bar, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
    context.fillPath()
}

let image = NSBitmapImageRep(cgImage: context.makeImage()!)
try image.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
