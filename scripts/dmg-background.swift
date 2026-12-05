// Draws the background of the CryptoBeat.dmg window (run by build.sh).
//
//   swift scripts/dmg-background.swift <output-folder>
//   -> background.png (640 x 452) and background@2x.png (Retina)
//
// The window is 640 x 480 including the title bar. Finder's path bar and
// status bar (a Finder-wide setting the DMG can't turn off) can cover the
// bottom ~56 pt, so everything is drawn in the top 396 pt; below is plain.
// Icon positions must match DMG_ICON_* in build.sh:
//   Install CryptoBeat.pkg at x = 200, README at x = 440, both at y = 190.

import AppKit

let width: CGFloat = 640, height: CGFloat = 452
let installerX: CGFloat = 200, readmeX: CGFloat = 440, iconY: CGFloat = 190

let navy = NSColor(srgbRed: 0.04, green: 0.12, blue: 0.29, alpha: 1)
let slate = NSColor(srgbRed: 0.33, green: 0.40, blue: 0.52, alpha: 1)
let orange = NSColor(srgbRed: 0.97, green: 0.58, blue: 0.10, alpha: 1)

func render(scale: CGFloat, to path: String) {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(width * scale), pixelsHigh: Int(height * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
        fatalError("Can't create the image")
    }
    rep.size = NSSize(width: width, height: height)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    // AppKit's y axis points up; positions below are measured from the top
    func top(_ y: CGFloat) -> CGFloat { height - y }

    func text(_ string: String, size: CGFloat, weight: NSFont.Weight, color: NSColor,
              centerX: CGFloat, fromTop y: CGFloat) {
        let attributed = NSAttributedString(string: string, attributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
        ])
        let size = attributed.size()
        attributed.draw(at: NSPoint(x: centerX - size.width / 2, y: top(y) - size.height / 2))
    }

    // Soft white -> light blue. Light, so Finder's dark file names stay
    // readable in both Light and Dark Mode.
    NSGradient(starting: .white, ending: NSColor(srgbRed: 0.90, green: 0.94, blue: 1.0, alpha: 1))!
        .draw(in: NSRect(x: 0, y: 0, width: width, height: height), angle: -90)

    // Soft orange glow behind the installer icon
    let glow = NSPoint(x: installerX, y: top(iconY))
    NSGradient(starting: orange.withAlphaComponent(0.16), ending: orange.withAlphaComponent(0))!
        .draw(fromCenter: glow, radius: 0, toCenter: glow, radius: 100, options: [])

    text("CryptoBeat", size: 30, weight: .bold, color: navy, centerX: width / 2, fromTop: 46)
    text("Live stock & crypto prices in your menu bar", size: 14, weight: .regular, color: slate,
         centerX: width / 2, fromTop: 78)

    // Hints below the file names (Finder draws the names at about iconY + 72)
    text("↑  Double-click to install", size: 13, weight: .semibold, color: orange,
         centerX: installerX, fromTop: iconY + 104)
    text("Opens the guide online", size: 12, weight: .regular, color: slate,
         centerX: readmeX, fromTop: iconY + 104)

    // Footer
    let line = NSBezierPath()
    line.move(to: NSPoint(x: 40, y: top(336)))
    line.line(to: NSPoint(x: width - 40, y: top(336)))
    slate.withAlphaComponent(0.2).setStroke()
    line.lineWidth = 1
    line.stroke()
    text("Starts at login  ·  Lives in your menu bar  ·  No Dock icon", size: 11, weight: .regular, color: slate,
         centerX: width / 2, fromTop: 362)

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]),
          (try? png.write(to: URL(fileURLWithPath: path))) != nil else {
        fatalError("Can't write \(path)")
    }
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: swift dmg-background.swift <output-folder>\n".utf8))
    exit(2)
}
let folder = CommandLine.arguments[1]
render(scale: 1, to: folder + "/background.png")
render(scale: 2, to: folder + "/background@2x.png")
