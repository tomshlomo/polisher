import AppKit
import Foundation
import ServiceManagement

@MainActor
final class AppController {
    private let statusItem: NSStatusItem
    private let hotkeyManager = HotkeyManager()
    private let textService = FocusedTextService()
    private let openAIClient = OpenAIClient()
    private let keychainService = KeychainService.shared
    private let suggestionWindowController = SuggestionWindowController()
    private var config: AppConfig?
    private var isBusy = false
    private var lastStatusMessage = "Not loaded"

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
        configureStatusItem()
        rebuildMenu()
    }

    func start() {
        do {
            let config = try ConfigLoader.load()
            self.config = config
            try configureLaunchAtLogin(config.launchAtLogin)
            try registerHotkeys(using: config)
            migrateAPIKeyFromEnvironmentIfNeeded()
            if ensureAPIKeyAvailable(promptIfMissing: true) {
                setBusy(false, message: "Ready")
            } else {
                setBusy(false, message: "Missing API key")
            }
        } catch {
            hotkeyManager.unregisterAll()
            self.config = nil
            setBusy(false, message: "Config error")
            presentError(error, title: "Polisher configuration error")
        }
    }

    private func configureStatusItem() {
        let image = NSImage(systemSymbolName: "wand.and.stars", accessibilityDescription: "Polisher")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.title = ""
    }

    private func configureLaunchAtLogin(_ enabled: Bool) throws {
        let service = SMAppService.mainApp

        if enabled {
            do {
                try service.register()
            } catch {
                // Ignore launch-at-login failures during development builds such as `swift run`.
            }
        } else if service.status == .enabled {
            try? service.unregister()
        }
    }

    private func registerHotkeys(using config: AppConfig) throws {
        try hotkeyManager.register(shortcut: config.selectionShortcut, action: .polishSelection) { [weak self] in
            self?.beginPolish(mode: .selection)
        }

        try hotkeyManager.register(shortcut: config.fullTextShortcut, action: .polishFullText) { [weak self] in
            self?.beginPolish(mode: .fullText)
        }

        rebuildMenu()
    }

    private func beginPolish(mode: ReplacementMode) {
        guard !isBusy else {
            NSSound.beep()
            return
        }

        guard let config else {
            presentError(ConfigError.invalid("Configuration was not loaded."), title: "Polisher unavailable")
            return
        }

        guard ensureAPIKeyAvailable(promptIfMissing: true) else {
            setBusy(false, message: "Missing API key")
            return
        }

        do {
            let target = try textService.captureTarget(mode: mode)
            let selectedText = extractSelectedText(from: target)
            setBusy(true, message: mode == .selection ? "Polishing selection…" : "Polishing full text…")

            Task {
                do {
                    let polishedText = try await openAIClient.polish(text: selectedText, config: config, mode: mode)
                    await MainActor.run {
                        self.setBusy(false, message: "Ready")
                        self.showSuggestion(polishedText, for: target)
                    }
                } catch {
                    await MainActor.run {
                        self.setBusy(false, message: "Ready")
                        self.presentError(error, title: "Polisher request failed")
                    }
                }
            }
        } catch {
            presentError(error, title: "Polisher could not read text")
        }
    }

    private func extractSelectedText(from target: TextTarget) -> String {
        let nsText = target.originalText as NSString
        let range = NSRange(location: target.selectedRange.location, length: target.selectedRange.length)
        return nsText.substring(with: range)
    }

    private func showSuggestion(_ suggestion: String, for target: TextTarget) {
        suggestionWindowController.present(text: suggestion) { [weak self] action in
            guard let self else {
                return
            }

            switch action {
            case .accept:
                Task { @MainActor in
                    await self.acceptSuggestion(suggestion, for: target)
                }
            case .cancel, .copyToClipboard:
                break
            }
        }
    }

    private func setBusy(_ busy: Bool, message: String) {
        isBusy = busy
        lastStatusMessage = message
        statusItem.button?.title = busy ? "…" : ""
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "Polisher", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        let statusItem = NSMenuItem(title: lastStatusMessage, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        menu.addItem(statusItem)

        let configItem = NSMenuItem(
            title: ConfigLoader.defaultConfigURL.path(percentEncoded: false),
            action: nil,
            keyEquivalent: ""
        )
        configItem.isEnabled = false
        menu.addItem(configItem)

        menu.addItem(.separator())

        let apiKeyItem = NSMenuItem(title: "Set API Key…", action: #selector(promptForAPIKeyFromMenu), keyEquivalent: "")
        apiKeyItem.target = self
        menu.addItem(apiKeyItem)

        let quitItem = NSMenuItem(title: "Quit", action: #selector(AppDelegate.quit), keyEquivalent: "q")
        quitItem.target = NSApp.delegate
        menu.addItem(quitItem)

        self.statusItem.menu = menu
    }

    private func presentError(_ error: Error, title: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")

        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    private func acceptSuggestion(_ suggestion: String, for target: TextTarget) async {
        reactivateSourceApplication(for: target)

        do {
            try await Task.sleep(for: .milliseconds(150))
            try textService.replaceText(suggestion, in: target)
            try await Task.sleep(for: .milliseconds(75))
            try textService.placeCursorAtEndOfReplacement(suggestion, in: target)
        } catch {
            presentError(error, title: "Polisher could not replace text")
        }
    }

    private func reactivateSourceApplication(for target: TextTarget) {
        guard target.applicationProcessID > 0,
              let application = NSRunningApplication(processIdentifier: target.applicationProcessID)
        else {
            return
        }

        application.activate()
    }

    private func migrateAPIKeyFromEnvironmentIfNeeded() {
        guard (try? keychainService.apiKey()) == nil,
              let apiKey = ProcessInfo.processInfo.environment["OPENAI_API_KEY"],
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            return
        }

        try? keychainService.saveAPIKey(apiKey)
    }

    private func ensureAPIKeyAvailable(promptIfMissing: Bool) -> Bool {
        if let apiKey = try? keychainService.apiKey(), !apiKey.isEmpty {
            return true
        }

        guard promptIfMissing else {
            return false
        }

        return promptForAPIKey(
            title: "OpenAI API Key Required",
            message: "Polisher stores your OpenAI API key in Keychain so it can work as a login item."
        )
    }

    @objc private func promptForAPIKeyFromMenu() {
        if promptForAPIKey(
            title: "Set OpenAI API Key",
            message: "Enter the OpenAI API key to store in Keychain."
        ) {
            setBusy(false, message: "Ready")
        }
    }

    private func promptForAPIKey(title: String, message: String) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = message

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        if let existingKey = try? keychainService.apiKey() {
            textField.stringValue = existingKey
        }
        alert.accessoryView = textField
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()

        guard response == .alertFirstButtonReturn else {
            return false
        }

        do {
            try keychainService.saveAPIKey(textField.stringValue)
            return true
        } catch {
            presentError(error, title: "Polisher could not save the API key")
            return false
        }
    }
}
