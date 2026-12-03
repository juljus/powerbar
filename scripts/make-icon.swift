// Renders Resources/AppIcon.icns. Run from the repo root: `make icon`.
import AppKit
import SwiftUI

struct Icon: View {
    var body: some View {
        ZStack {
            // macOS icon grid: an 824 pt rounded square centered on a 1024 pt canvas.
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 4)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 20, y: 12)
            Image(systemName: "bolt.fill")
                .font(.system(size: 500, weight: .regular))
                .foregroundStyle(LinearGradient(
                    colors: [Color(red: 0.45, green: 0.8, blue: 1.0), Color(red: 0.1, green: 0.45, blue: 1.0)],
                    startPoint: .top,
                    endPoint: .bottom
                ))
                .shadow(color: Color(red: 0.2, green: 0.55, blue: 1.0).opacity(0.5), radius: 30)
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor
func png(size: Int) -> Data {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = CGFloat(size) / 1024
    let image = renderer.cgImage!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try MainActor.assumeIsolated { png(size: base) }.write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try MainActor.assumeIsolated { png(size: base * 2) }.write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)
