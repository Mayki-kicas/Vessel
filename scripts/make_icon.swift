#!/usr/bin/env swift
// Génère AppIcon.icns pour ContainerUI — dégradé arrondi + glyphe SF Symbol,
// rendu entièrement via AppKit (aucune dépendance externe).
//
// Usage : swift scripts/make_icon.swift <chemin/vers/AppIcon.icns>

import AppKit
import Foundation

let outPath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "build/AppIcon.icns"

/// Dessine l'icône à une taille donnée (en pixels) et renvoie le PNG.
func renderPNG(_ pixels: Int) -> Data {
    let size = NSSize(width: pixels, height: pixels)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let full = NSRect(origin: .zero, size: size)

    // Fond arrondi façon icône macOS (~22 % de rayon).
    let radius = CGFloat(pixels) * 0.22
    let bg = NSBezierPath(roundedRect: full, xRadius: radius, yRadius: radius)
    bg.addClip()

    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.36, green: 0.42, blue: 0.95, alpha: 1),  // indigo
        NSColor(calibratedRed: 0.55, green: 0.30, blue: 0.90, alpha: 1)   // violet
    ])!
    gradient.draw(in: full, angle: -90)

    // Glyphe blanc centré (~52 % de la taille).
    let glyphSize = CGFloat(pixels) * 0.52
    let config = NSImage.SymbolConfiguration(pointSize: glyphSize, weight: .semibold)
    if let symbol = NSImage(systemSymbolName: "shippingbox.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(config) {
        let s = symbol.size
        let origin = NSPoint(x: (CGFloat(pixels) - s.width) / 2,
                             y: (CGFloat(pixels) - s.height) / 2)
        let glyphRect = NSRect(origin: origin, size: s)

        // Teinte le symbole (template) en blanc via sourceAtop.
        NSColor.white.set()
        symbol.draw(in: glyphRect)
        glyphRect.fill(using: .sourceAtop)
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// Construit un .iconset temporaire puis le convertit via iconutil.
let tmp = NSTemporaryDirectory() + "ContainerUI-\(ProcessInfo.processInfo.processIdentifier).iconset"
try? FileManager.default.removeItem(atPath: tmp)
try! FileManager.default.createDirectory(atPath: tmp, withIntermediateDirectories: true)

let variants: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),     ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),     ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),  ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),  ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),  ("icon_512x512@2x.png", 1024)
]

for v in variants {
    let data = renderPNG(v.px)
    try! data.write(to: URL(fileURLWithPath: "\(tmp)/\(v.name)"))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmp, "-o", outPath]
try! proc.run()
proc.waitUntilExit()
try? FileManager.default.removeItem(atPath: tmp)

if proc.terminationStatus == 0 {
    print("✓ Icône générée : \(outPath)")
} else {
    FileHandle.standardError.write("✗ iconutil a échoué (\(proc.terminationStatus))\n".data(using: .utf8)!)
    exit(1)
}
