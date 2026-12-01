import AppKit
import PowerCore
import SwiftUI

@MainActor
final class StatusController: NSObject, NSMenuDelegate {
    /// The SMC refreshes its power keys once per second, so reading faster shows nothing new.
    private static let tickSeconds: TimeInterval = 1
    private static let historySeconds: TimeInterval = 300

    private let model = PowerModel()
    /// Every glyph, the decimal point included, has the same advance, so titles of equal length match in width.
    private static let titleFont = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dropdownItem = NSMenuItem()
    private let loginItem = NSMenuItem()
    private var tickTimer: Timer?
    private var historyTimer: Timer?
    private var shownStatus: MenuBarStatus?

    override init() {
        super.init()

        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(dropdownItem)
        menu.addItem(.separator())
        loginItem.target = self
        loginItem.action = #selector(toggleLoginItem)
        menu.addItem(loginItem)
        let quitItem = NSMenuItem(title: "Quit PowerBar", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        statusItem.menu = menu

        LoginItemService.applyFirstLaunchDefault()
        fixWidth()
        updateTitle()
        tickTimer = schedule(every: Self.tickSeconds) { $0.tick() }
        model.reloadHistory()
        NotificationCenter.default.addObserver(
            self, selector: #selector(willTerminate), name: NSApplication.willTerminateNotification, object: nil
        )
    }

    /// The SwiftUI dropdown exists only while the menu is open, so a closed menu costs no rendering or graphics memory.
    func menuWillOpen(_ menu: NSMenu) {
        updateLoginItem()
        model.reloadHistory()
        // Menus lay out item views by their frame, so the frame follows the SwiftUI content's size.
        let dropdown = NSHostingView(rootView: DropdownView(model: model) { [weak self] size in
            self?.dropdownItem.view?.setFrameSize(size)
        })
        dropdown.setFrameSize(dropdown.fittingSize)
        dropdownItem.view = dropdown
        historyTimer = schedule(every: Self.historySeconds) { $0.model.reloadHistory() }
    }

    func menuDidClose(_ menu: NSMenu) {
        dropdownItem.view = nil
        historyTimer?.invalidate()
        historyTimer = nil
    }

    private func tick() {
        model.tick()
        updateTitle()
    }

    /// Skips unchanged statuses: every title change redraws the menu bar item's snapshot.
    private func updateTitle() {
        let status = MenuBarStatus(model.live)
        guard status != shownStatus, let button = statusItem.button else { return }
        shownStatus = status
        var attributes: [NSAttributedString.Key: Any] = [
            .font: Self.titleFont,
        ]
        switch status.kind {
        case .normal: break
        case .drainingOnCharger: attributes[.foregroundColor] = NSColor.systemOrange
        case .systemPowerError, .batteryError: attributes[.foregroundColor] = NSColor.systemRed
        }
        button.attributedTitle = NSAttributedString(string: status.title, attributes: attributes)
        button.setAccessibilityLabel(Self.accessibilityLabel(status))
    }

    /// Sizes the item for the longest title so it never shifts its neighbours; shorter titles sit centred.
    private func fixWidth() {
        guard let button = statusItem.button else { return }
        let widest = String(repeating: "0", count: MenuBarStatus.maxTitleLength)
        button.attributedTitle = NSAttributedString(string: widest, attributes: [.font: Self.titleFont])
        statusItem.length = button.fittingSize.width
    }

    private static func accessibilityLabel(_ status: MenuBarStatus) -> String {
        switch status.kind {
        case .normal: "System power draw \(status.title) watts"
        case .drainingOnCharger: "System power draw \(status.title) watts, battery draining on the charger"
        case .systemPowerError: "System power reading failed, open the menu for details"
        case .batteryError: "System power draw \(status.title) watts, battery reading failed"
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

    @objc private func willTerminate() {
        tickTimer?.invalidate()
        model.close()
    }

    /// Read on every open: the user can change it in System Settings at any time.
    private func updateLoginItem() {
        let state = LoginItem.menu(for: LoginItemService.status)
        loginItem.title = state.title
        loginItem.state = state.checked ? .on : .off
        loginItem.representedObject = state.action
    }

    @objc private func toggleLoginItem() {
        guard let action = loginItem.representedObject as? LoginItem.Action else { return }
        LoginItemService.perform(action)
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
