// Draws the app icon and writes it to Support/AppIcon.icns:
//
//     swift scripts/make-icon.swift
//
// Two shapes on one colour: a disk too big for the tile, and a square of light.
// The shapes are flat; the light on them is the little that system icons carry.

import AppKit
import SwiftUI

struct IconView: View {
    private let tile = RoundedRectangle(cornerRadius: 185, style: .continuous)

    var body: some View {
        ZStack {
            // Lit from above, like every tile in the Dock.
            LinearGradient(
                colors: [Color(red: 1.0, green: 0.84, blue: 0.16), Color(red: 0.96, green: 0.73, blue: 0.02)],
                startPoint: .top,
                endPoint: .bottom
            )
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.17), Color(white: 0.05)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 860, height: 860)
                .shadow(color: .black.opacity(0.22), radius: 22, y: 8)
                .offset(x: -150, y: 190)
            Rectangle()
                .fill(
                    LinearGradient(
                        colors: [.white, Color(white: 0.93)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 124, height: 124)
                .shadow(color: .black.opacity(0.18), radius: 8, y: 5)
                .offset(x: 230, y: -230)
        }
        // The macOS icon grid: an 824-point rounded square in a 1024-point canvas.
        .frame(width: 824, height: 824)
        .clipShape(tile)
        .overlay {
            // The bright upper edge of a lit tile.
            tile.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.45), .clear], startPoint: .top, endPoint: .center),
                lineWidth: 4
            )
        }
        .shadow(color: .black.opacity(0.3), radius: 10, y: 10)
        .frame(width: 1024, height: 1024)
    }
}

@MainActor
func writeIcon() throws {
    let root = URL(filePath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
    let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: iconset) }

    for (name, pixels) in [
        ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
        ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)
    ] {
        let renderer = ImageRenderer(content: IconView())
        renderer.scale = Double(pixels) / 1024
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: iconset.appending(path: "icon_\(name).png"))
    }

    let output = root.appending(path: "Support/AppIcon.icns")
    let iconutil = Process()
    iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
    iconutil.arguments = ["--convert", "icns", "--output", output.path, iconset.path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
    print(output.path)
}

try MainActor.assumeIsolated {
    try writeIcon()
}
