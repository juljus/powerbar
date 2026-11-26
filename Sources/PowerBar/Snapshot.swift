import AppKit
import SwiftUI

/// Renders the dropdown with live data to a PNG, for the README and for checking layout without opening the menu.
@MainActor
enum Snapshot {
    /// `PowerBar --snapshot <file.png> [seconds]` samples for `seconds` (default 30) so the live chart has data, then renders.
    static func run(_ arguments: [String]) async -> Int32 {
        guard let path = arguments.first else {
            FileHandle.standardError.write(Data("usage: PowerBar --snapshot <file.png> [seconds]\n".utf8))
            return 64
        }
        let seconds = arguments.dropFirst().first.flatMap(Int.init) ?? 30
        let model = PowerModel()
        model.reloadHistory()
        for _ in 0..<seconds {
            try? await Task.sleep(for: .seconds(1))
            model.tick()
        }
        await model.historyLoaded()
        let view = DropdownView(model: model) { _ in }
            .background(Color(white: 0.17), in: RoundedRectangle(cornerRadius: 10))
            .padding(1)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else {
            FileHandle.standardError.write(Data("cannot render the dropdown\n".utf8))
            return 1
        }
        do {
            try png.write(to: URL(fileURLWithPath: path))
        } catch {
            FileHandle.standardError.write(Data("cannot write \(path): \(error)\n".utf8))
            return 1
        }
        model.close()
        return 0
    }
}
