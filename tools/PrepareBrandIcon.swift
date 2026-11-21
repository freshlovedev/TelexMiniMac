import AppKit
import Foundation

let path = CommandLine.arguments[1]
let output = CommandLine.arguments[2]
guard let image = NSImage(contentsOfFile: path),
  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
  let ctx = NSGraphicsContext(bitmapImageRep: bitmap) else { fatalError("Invalid TelexMini image") }
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
let clip = NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 1024, height: 1024),
  xRadius: 218, yRadius: 218)
clip.addClip()
// Crop generated concept's white showcase surround, keeping only icon 2.
let inputRect = NSRect(x: 124, y: 124, width: 1006, height: 1006)
image.draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024),
  from: inputRect, operation: .copy, fraction: 1.0,
  respectFlipped: false, hints: [.interpolation: NSImageInterpolation.high])
ctx.flushGraphics()
NSGraphicsContext.restoreGraphicsState()
guard let data = bitmap.representation(using: .png, properties: [:]) else { fatalError("PNG encoding failed") }
try data.write(to: URL(fileURLWithPath: output), options: .atomic)
print("BRAND_ICON=" + output)
