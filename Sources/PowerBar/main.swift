import AppKit

let arguments = CommandLine.arguments.dropFirst()
switch arguments.first {
case "--snapshot":
    Task { @MainActor in exit(await Snapshot.run(Array(arguments.dropFirst()))) }
    RunLoop.main.run()
    exit(0)
case "--login-item-status":
    print(MainActor.assumeIsolated { LoginItemService.status })
    exit(0)
case "--unregister-login-item":
    // For `make uninstall`, so no login item outlives the app.
    MainActor.assumeIsolated { LoginItemService.perform(.unregister) }
    exit(0)
default:
    break
}

let app = NSApplication.shared
let controller = StatusController()
app.run()
