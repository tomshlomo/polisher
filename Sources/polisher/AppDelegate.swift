import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appController: AppController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        appController = AppController(statusItem: statusItem)
        appController?.start()
    }

    @objc func quit() {
        NSApp.terminate(nil)
    }
}
