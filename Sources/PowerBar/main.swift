import AppKit

let arguments = CommandLine.arguments.dropFirst()
if arguments.first == "--snapshot" {
    Task { @MainActor in exit(await Snapshot.run(Array(arguments.dropFirst()))) }
    RunLoop.main.run()
    exit(0)
}

let app = NSApplication.shared
let controller = StatusController()
app.run()
