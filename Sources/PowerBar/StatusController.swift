import AppKit
import PowerCore
import SwiftUI

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    private static let dashboardURL = URL(string: "https://claude.ai/artifact/ARV4WH9D7EDqSUBisN8VfT")!
    private static let closedPollSeconds: TimeInterval = 5
    private static let openPollSeconds: TimeInterval = 2
    private static let historySeconds: TimeInterval = 300

    private static let normalSymbol = symbol("bolt.fill", label: "System power draw")
    private static let drainingSymbol = symbol("bolt.trianglebadge.exclamationmark.fill", label: "Battery draining on the charger", color: .systemOrange)
    private static let errorSymbol = symbol("exclamationmark.triangle", label: "Battery reading failed", color: .systemRed)

    private let model = PowerModel()
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dropdownItem = NSMenuItem()
    private var liveTimer: Timer?
    private var historyTimer: Timer?
    private var shownStatus: MenuBarStatus?

    override init() {
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(dropdownItem)
        menu.addItem(.separator())
        menu.addItem(item("Open dashboard", action: #selector(openDashboard), key: "d"))
        menu.addItem(item("Quit PowerBar", action: #selector(quit), key: "q"))
        statusItem.menu = menu

        updateTitle()
        liveTimer = schedule(every: Self.closedPollSeconds) { $0.pollLive() }
        model.reloadHistory()
    }

    /// The SwiftUI dropdown exists only while the menu is open, so a closed menu costs no rendering or graphics memory.
    func menuWillOpen(_ menu: NSMenu) {
        pollLive()
        model.reloadHistory()
        let dropdown = MenuItemHostingView(rootView: DropdownView(model: model))
        dropdown.setFrameSize(dropdown.fittingSize)
        dropdownItem.view = dropdown
        liveTimer?.invalidate()
        liveTimer = schedule(every: Self.openPollSeconds) { $0.pollLive() }
        historyTimer = schedule(every: Self.historySeconds) { $0.model.reloadHistory() }
    }

    func menuDidClose(_ menu: NSMenu) {
        dropdownItem.view = nil
        liveTimer?.invalidate()
        historyTimer?.invalidate()
        historyTimer = nil
        liveTimer = schedule(every: Self.closedPollSeconds) { $0.pollLive() }
    }

    private func pollLive() {
        model.pollLive()
        updateTitle()
    }

    /// Skips unchanged statuses: every title change redraws the menu bar item's snapshot.
    private func updateTitle() {
        let status = MenuBarStatus(live: model.live)
        guard status != shownStatus, let button = statusItem.button else { return }
        shownStatus = status
        button.image = switch status.kind {
        case .normal: Self.normalSymbol
        case .drainingOnCharger: Self.drainingSymbol
        case .error: Self.errorSymbol
        }
        button.imagePosition = .imageLeading
        button.attributedTitle = NSAttributedString(
            string: " " + status.title,
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)]
        )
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
    private static func symbol(_ name: String, label: String, color: NSColor? = nil) -> NSImage {
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: label) else {
            fatalError("SF Symbol \(name) is not available")
        }
        guard let color else { return image }
        return image.withSymbolConfiguration(NSImage.SymbolConfiguration(paletteColors: [color]))!
    }
}

/// Menus lay out item views by their frame, so the frame follows the SwiftUI content's size.
private final class MenuItemHostingView<Content: View>: NSHostingView<Content> {
    override func invalidateIntrinsicContentSize() {
        super.invalidateIntrinsicContentSize()
        setFrameSize(fittingSize)
    }
}
