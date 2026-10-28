import AppKit
import PowerCore
import SwiftUI

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    private static let dashboardURL = URL(string: "https://claude.ai/artifact/ARV4WH9D7EDqSUBisN8VfT")!
    private static let closedPollSeconds: TimeInterval = 5
    private static let openPollSeconds: TimeInterval = 2
    private static let historySeconds: TimeInterval = 300

    private static let normalSymbol = symbol("bolt.fill")
    private static let drainingSymbol = symbol("bolt.trianglebadge.exclamationmark.fill", color: .systemOrange)
    private static let errorSymbol = symbol("exclamationmark.triangle", color: .systemRed)

    private let model = PowerModel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dropdown: NSHostingView<DropdownView>
    private var liveTimer: Timer?
    private var historyTimer: Timer?

    override init() {
        dropdown = NSHostingView(rootView: DropdownView(model: model))
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        let dropdownItem = NSMenuItem()
        dropdownItem.view = dropdown
        menu.addItem(dropdownItem)
        menu.addItem(.separator())
        menu.addItem(item("Open dashboard", action: #selector(openDashboard), key: "d"))
        menu.addItem(item("Quit PowerBar", action: #selector(quit), key: "q"))
        statusItem.menu = menu

        updateTitle()
        liveTimer = schedule(every: Self.closedPollSeconds) { $0.pollLive() }
        model.reloadHistory {}
    }

    func menuWillOpen(_ menu: NSMenu) {
        pollLive()
        model.reloadHistory { [weak self] in self?.fitDropdown() }
        fitDropdown()
        liveTimer?.invalidate()
        liveTimer = schedule(every: Self.openPollSeconds) { $0.pollLive() }
        historyTimer = schedule(every: Self.historySeconds) { controller in
            controller.model.reloadHistory { [weak controller] in controller?.fitDropdown() }
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        liveTimer?.invalidate()
        historyTimer?.invalidate()
        historyTimer = nil
        liveTimer = schedule(every: Self.closedPollSeconds) { $0.pollLive() }
    }

    private func pollLive() {
        model.pollLive()
        updateTitle()
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let image: NSImage
        let title: String
        switch model.live {
        case .success(let reading):
            title = PowerFormat.watts(reading.systemLoadWatts)
            image = reading.isDrainingOnCharger ? Self.drainingSymbol : Self.normalSymbol
        case .failure:
            title = "--"
            image = Self.errorSymbol
        }
        button.image = image
        button.imagePosition = .imageLeading
        button.attributedTitle = NSAttributedString(
            string: " " + title,
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)]
        )
    }

    /// Menus size item views by their frame, so the frame follows the SwiftUI content.
    private func fitDropdown() {
        dropdown.layoutSubtreeIfNeeded()
        dropdown.setFrameSize(dropdown.fittingSize)
    }

    /// A timer that also fires while the menu tracks events.
    private func schedule(every seconds: TimeInterval, _ action: @escaping @MainActor (StatusController) -> Void) -> Timer {
        let timer = Timer(timeInterval: seconds, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
        timer.tolerance = seconds / 5
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    private func item(_ title: String, action: Selector, key: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func openDashboard() {
        NSWorkspace.shared.open(Self.dashboardURL)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    /// Without `color` the symbol is a template and follows the menu bar appearance.
    private static func symbol(_ name: String, color: NSColor? = nil) -> NSImage {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: "Power") else {
            fatalError("SF Symbol \(name) is not available")
        }
        guard let color else { return image }
        return image.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color]))!
    }
}
