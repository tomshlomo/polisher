import AppKit
import SwiftUI

enum SuggestionAction: Equatable, Sendable {
    case accept
    case cancel
    case copyToClipboard
}

enum SuggestionKeyActionResolver {
    static func action(for event: NSEvent) -> SuggestionAction? {
        switch event.keyCode {
        case 36, 76:
            return .accept
        case 53:
            return .cancel
        case 8 where event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command):
            return .copyToClipboard
        default:
            return nil
        }
    }
}

@MainActor
final class SuggestionWindowController: NSObject, NSWindowDelegate {
    private var window: NSPanel?
    private var eventMonitor: Any?
    private var completion: ((SuggestionAction) -> Void)?
    private var hasCompleted = false
    private var suggestionText = ""

    func present(text: String, completion: @escaping (SuggestionAction) -> Void) {
        closeWindow()

        hasCompleted = false
        suggestionText = text
        self.completion = completion

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 320),
            styleMask: [.titled, .closable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Polished Text"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.center()
        panel.delegate = self
        panel.contentViewController = NSHostingController(rootView: SuggestionView(text: text))

        window = panel
        installEventMonitor()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        finish(.cancel)
    }

    private func installEventMonitor() {
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, let action = SuggestionKeyActionResolver.action(for: event) else {
                return event
            }

            self.handle(action)
            return nil
        }
    }

    private func handle(_ action: SuggestionAction) {
        if action == .copyToClipboard {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(suggestionText, forType: .string)
        }

        finish(action)
    }

    private func finish(_ action: SuggestionAction) {
        guard !hasCompleted else {
            return
        }

        hasCompleted = true
        let handler = completion
        closeWindow()
        handler?(action)
    }

    private func closeWindow() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }

        window?.delegate = nil
        window?.orderOut(nil)
        window?.close()
        window = nil
        completion = nil
    }
}

private struct SuggestionView: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Suggested revision")
                .font(.headline)

            ScrollView {
                Text(text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text("Enter replaces the original text. Esc cancels. Cmd+C copies this suggestion and closes the window.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(minWidth: 520, minHeight: 320)
    }
}
