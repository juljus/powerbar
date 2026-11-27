import Testing
@testable import PowerCore

@Suite struct LoginItemTests {
    @Test func enabledIsCheckedAndTurnsOff() {
        #expect(LoginItem.menu(for: .enabled) == LoginItem.Menu(title: "Open at Login", checked: true, action: .unregister))
    }

    @Test func notRegisteredIsUncheckedAndTurnsOn() {
        #expect(LoginItem.menu(for: .notRegistered) == LoginItem.Menu(title: "Open at Login", checked: false, action: .register))
    }

    @Test func pendingApprovalSendsTheUserToSystemSettings() {
        #expect(LoginItem.menu(for: .requiresApproval) == LoginItem.Menu(title: "Open at Login (approve in System Settings)", checked: false, action: .openSettings))
    }

    @Test func registersOnlyOnTheFirstLaunch() {
        #expect(LoginItem.registersOnLaunch(status: .notRegistered, firstLaunch: true))
        #expect(!LoginItem.registersOnLaunch(status: .notRegistered, firstLaunch: false))
        #expect(!LoginItem.registersOnLaunch(status: .enabled, firstLaunch: true))
        #expect(!LoginItem.registersOnLaunch(status: .requiresApproval, firstLaunch: true))
    }
}
