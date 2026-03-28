import ApplicationServices
import Foundation

enum FocusedTextServiceError: LocalizedError {
    case accessibilityDenied
    case noFocusedElement
    case unsupportedTarget
    case emptySelection
    case targetChanged
    case replacementFailed

    var errorDescription: String? {
        switch self {
        case .accessibilityDenied:
            return "Polisher needs Accessibility access in System Settings to read and replace text."
        case .noFocusedElement:
            return "No focused text field was found."
        case .unsupportedTarget:
            return "The focused control does not expose editable text through macOS Accessibility APIs."
        case .emptySelection:
            return "There is no selected text to polish."
        case .targetChanged:
            return "The focused text changed before replacement. Try again."
        case .replacementFailed:
            return "The text could not be replaced in the focused control."
        }
    }
}

final class FocusedTextService {
    func captureTarget(mode: ReplacementMode) throws -> TextTarget {
        guard requestAccessibilityIfNeeded() else {
            throw FocusedTextServiceError.accessibilityDenied
        }

        let focusedElement = try focusedElement()
        guard try isEditableTextField(focusedElement) else {
            throw FocusedTextServiceError.unsupportedTarget
        }

        let fullText = try stringAttribute(kAXValueAttribute, on: focusedElement)

        switch mode {
        case .selection:
            let selectedRange = try selectedTextRange(on: focusedElement)
            guard selectedRange.length > 0 else {
                throw FocusedTextServiceError.emptySelection
            }

            return TextTarget(
                element: focusedElement,
                originalText: fullText,
                selectedRange: selectedRange,
                mode: .selection,
                applicationProcessID: processID(for: focusedElement)
            )
        case .fullText:
            return TextTarget(
                element: focusedElement,
                originalText: fullText,
                selectedRange: CFRange(location: 0, length: fullText.utf16.count),
                mode: .fullText,
                applicationProcessID: processID(for: focusedElement)
            )
        }
    }

    func replaceText(_ polishedText: String, in target: TextTarget) throws {
        guard requestAccessibilityIfNeeded() else {
            throw FocusedTextServiceError.accessibilityDenied
        }

        let currentValue = try stringAttribute(kAXValueAttribute, on: target.element)
        guard currentValue == target.originalText else {
            throw FocusedTextServiceError.targetChanged
        }

        let originalNSString = currentValue as NSString
        let replacementRange = NSRange(location: target.selectedRange.location, length: target.selectedRange.length)
        let newValue = originalNSString.replacingCharacters(in: replacementRange, with: polishedText)

        let setStatus = AXUIElementSetAttributeValue(target.element, kAXValueAttribute as CFString, newValue as CFTypeRef)
        guard setStatus == .success else {
            throw FocusedTextServiceError.replacementFailed
        }
    }

    func placeCursorAtEndOfReplacement(_ polishedText: String, in target: TextTarget) throws {
        guard requestAccessibilityIfNeeded() else {
            throw FocusedTextServiceError.accessibilityDenied
        }

        try setSelectedRange(
            CFRange(location: target.selectedRange.location + polishedText.utf16.count, length: 0),
            on: target.element
        )
    }

    private func requestAccessibilityIfNeeded() -> Bool {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    private func focusedElement() throws -> AXUIElement {
        let systemWideElement = AXUIElementCreateSystemWide()
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(systemWideElement, kAXFocusedUIElementAttribute as CFString, &value)

        guard status == .success, let value else {
            throw FocusedTextServiceError.noFocusedElement
        }

        return value as! AXUIElement
    }

    private func isEditableTextField(_ element: AXUIElement) throws -> Bool {
        var isSettable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &isSettable)
        guard status == .success else {
            return false
        }

        let value = try? stringAttribute(kAXValueAttribute, on: element)
        return isSettable.boolValue && value != nil
    }

    private func stringAttribute(_ name: String, on element: AXUIElement) throws -> String {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, name as CFString, &value)
        guard status == .success, let stringValue = value as? String else {
            throw FocusedTextServiceError.unsupportedTarget
        }
        return stringValue
    }

    private func selectedTextRange(on element: AXUIElement) throws -> CFRange {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value)
        guard
            status == .success,
            let value,
            CFGetTypeID(value) == AXValueGetTypeID()
        else {
            throw FocusedTextServiceError.unsupportedTarget
        }
        let axValue = unsafeDowncast(value, to: AXValue.self)

        var range = CFRange()
        guard AXValueGetType(axValue) == .cfRange, AXValueGetValue(axValue, .cfRange, &range) else {
            throw FocusedTextServiceError.unsupportedTarget
        }

        return range
    }

    private func setSelectedRange(_ range: CFRange, on element: AXUIElement) throws {
        var mutableRange = range
        guard let rangeValue = AXValueCreate(.cfRange, &mutableRange) else {
            throw FocusedTextServiceError.replacementFailed
        }

        let status = AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, rangeValue)
        guard status == .success else {
            throw FocusedTextServiceError.replacementFailed
        }
    }

    private func processID(for element: AXUIElement) -> pid_t {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        return pid
    }
}
