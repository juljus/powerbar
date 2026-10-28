import AppKit
import PowerCore
import SwiftUI

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    private static let closedPollSeconds: TimeInterval = 5
    private static let openPollSeconds: TimeInterval = 2
    private static let historySeconds: TimeInterval = 300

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
        let quitItem = NSMenuItem(title: "Quit PowerBar", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu

        updateTitle()
        liveTimer = schedule(every: Self.closedPollSeconds) { $0.pollLive() }
        model.reloadHistory()
    }

    /// The SwiftUI dropdown exists only while the menu is open, so a closed menu costs no rendering or graphics memory.
    func menuWillOpen(_ menu: NSMenu) {
        pollLive()
        model.reloadHistory()
        // Menus lay out item views by their frame, so the frame follows the SwiftUI content's size.
        let dropdown = NSHostingView(rootView: DropdownView(model: model) { [weak self] size in
            self?.dropdownItem.view?.setFrameSize(size)
        })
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
        var attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
        ]
        switch status.kind {
        case .normal: break
        case .drainingOnCharger: attributes[.foregroundColor] = NSColor.systemOrange
        case .error: attributes[.foregroundColor] = NSColor.systemRed
        }
        button.attributedTitle = NSAttributedString(string: status.title, attributes: attributes)
        button.setAccessibilityLabel(Self.accessibilityLabel(status))
    }

    private static func accessibilityLabel(_ status: MenuBarStatus) -> String {
        switch status.kind {
        case .normal: "System power draw \(status.title) watts"
        case .drainingOnCharger: "System power draw \(status.title) watts, battery draining on the charger"
        case .error: "Battery reading failed"
        }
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

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
