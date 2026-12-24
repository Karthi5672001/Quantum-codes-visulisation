import AppKit
import Foundation

// Renders the Qubit3D app icon (1024x1024 PNG) with CoreGraphics:
// a Bloch sphere on a dark rounded tile, equator ring, qubit dots.

let size = 1024
let space = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else { exit(1) }

func color(_ r: Double, _ g: Double, _ b: Double, _ a: Double) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

// Tile
let tile = CGRect(x: 40, y: 40, width: 944, height: 944)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 200, cornerHeight: 200, transform: nil)
ctx.addPath(tilePath)
ctx.clip()
if let gradient = CGGradient(colorsSpace: space, colors: [
    color(0.10, 0.16, 0.29, 1) as CFTypeRef,
    color(0.04, 0.06, 0.13, 1) as CFTypeRef,
] as CFArray, locations: [0, 1]) {
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 984),
                           end: CGPoint(x: 512, y: 40), options: [])
}
ctx.restoreGState()
ctx.saveGState()
ctx.addPath(tilePath)
ctx.clip()

// Sphere body
let center = CGPoint(x: 512, y: 512)
let radius: CGFloat = 300
let sphere = CGRect(x: center.x - radius, y: center.y - radius, width: 600, height: 600)
if let gradient = CGGradient(colorsSpace: space, colors: [
    color(0.20, 0.32, 0.52, 0.95) as CFTypeRef,
    color(0.06, 0.11, 0.22, 0.98) as CFTypeRef,
] as CFArray, locations: [0, 1]) {
    ctx.saveGState()
    ctx.setFillColor(color(0.20, 0.32, 0.52, 0.95))
    ctx.fillEllipse(in: sphere)
    ctx.addEllipse(in: sphere)
    ctx.clip()
    ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 40,
                           endCenter: center, endRadius: radius, options: [])
    ctx.restoreGState()
}

// Axes (clipped to the sphere)
ctx.saveGState()
ctx.addEllipse(in: sphere)
ctx.clip()
ctx.setStrokeColor(color(1, 1, 1, 0.45))
ctx.setLineWidth(6)
ctx.move(to: CGPoint(x: center.x - radius, y: center.y))
ctx.addLine(to: CGPoint(x: center.x + radius, y: center.y))
ctx.move(to: CGPoint(x: center.x, y: center.y - radius))
ctx.addLine(to: CGPoint(x: center.x, y: center.y + radius))
ctx.strokePath()
ctx.restoreGState()

// Meridian and equator rings
ctx.setStrokeColor(color(1, 1, 1, 0.55))
ctx.setLineWidth(8)
ctx.addEllipse(in: CGRect(x: center.x - 95, y: center.y - radius, width: 190, height: 600))
ctx.strokePath()

ctx.setStrokeColor(color(1, 0.62, 0.25, 0.95))
ctx.setLineWidth(12)
ctx.addEllipse(in: CGRect(x: center.x - radius, y: center.y - 95, width: 600, height: 190))
ctx.strokePath()

// Sphere outline
ctx.setStrokeColor(color(0.35, 0.85, 1, 0.95))
ctx.setLineWidth(14)
ctx.addEllipse(in: sphere)
ctx.strokePath()

// Qubit dots
func dot(_ x: CGFloat, _ y: CGFloat, _ c: CGColor) {
    let r: CGFloat = 36
    ctx.setFillColor(c)
    ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    ctx.setStrokeColor(color(1, 1, 1, 0.95))
    ctx.setLineWidth(8)
    ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    ctx.strokePath()
}
dot(center.x, center.y + radius, color(1, 0.36, 0.36, 1))   // |1> pole, red
dot(center.x + radius, center.y, color(0.35, 0.95, 0.55, 1)) // equator, green
dot(center.x - 190, center.y, color(0.75, 0.55, 1, 1))       // equator, purple

// Sparkles
ctx.setFillColor(color(1, 1, 1, 0.7))
for point in [CGPoint(x: 180, y: 830), CGPoint(x: 850, y: 760),
              CGPoint(x: 780, y: 190), CGPoint(x: 220, y: 220)] {
    ctx.fillEllipse(in: CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14))
}
ctx.restoreGState()

guard let image = ctx.makeImage() else { exit(1) }
let rep = NSBitmapImageRep(cgImage: image)
guard let data = rep.representation(using: .png, properties: [:]) else { exit(1) }
let out = CommandLine.arguments[1]
try! data.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
