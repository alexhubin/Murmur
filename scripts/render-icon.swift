import AppKit
import SwiftUI

// Renders the macOS app-icon PNGs into the .iconset directory given by $OUT.
// Compiled together with Sources/Murmur/CatIcon.swift so it reuses the real
// mascot glyph. Driven by `make icon`, which then runs iconutil.

/// One macOS app-icon tile: gradient squircle with padding + white cat.
struct AppIconView: View {
    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let body = side * 0.80
            let corner = body * 0.2237
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(LinearGradient(
                        colors: [
                            Color(red: 0.34, green: 0.34, blue: 0.37),
                            Color(red: 0.11, green: 0.11, blue: 0.13),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ))
                    .frame(width: body, height: body)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .strokeBorder(.white.opacity(0.10), lineWidth: side * 0.004)
                            .frame(width: body, height: body)
                    )
                CatGlyph(mood: .idle, color: .white)
                    .frame(width: body * 0.56, height: body * 0.56)
                    .offset(y: body * 0.02)
            }
            .frame(width: side, height: side)
        }
    }
}

func savePNG(pixels: Int, name: String, dir: String) {
    let renderer = ImageRenderer(content: AppIconView().frame(width: CGFloat(pixels), height: CGFloat(pixels)))
    renderer.scale = 1
    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else {
        print("failed \(name)")
        return
    }
    try? png.write(to: URL(fileURLWithPath: "\(dir)/\(name)"))
}

@main
enum IconRenderer {
    static func main() {
        let dir = ProcessInfo.processInfo.environment["OUT"] ?? "."
        let tiles: [(Int, String)] = [
            (16, "icon_16x16.png"),
            (32, "icon_16x16@2x.png"),
            (32, "icon_32x32.png"),
            (64, "icon_32x32@2x.png"),
            (128, "icon_128x128.png"),
            (256, "icon_128x128@2x.png"),
            (256, "icon_256x256.png"),
            (512, "icon_256x256@2x.png"),
            (512, "icon_512x512.png"),
            (1024, "icon_512x512@2x.png"),
        ]
        for (px, name) in tiles {
            savePNG(pixels: px, name: name, dir: dir)
        }
        print("rendered \(tiles.count) icon tiles into \(dir)")
    }
}
