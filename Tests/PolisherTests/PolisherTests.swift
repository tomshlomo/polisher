import AppKit
import XCTest
@testable import Polisher

final class PolisherTests: XCTestCase {
    func testParsesValidConfig() throws {
        let json = """
        {
          "model": "gpt-5-mini",
          "prompt_template": "Prompt",
          "selection_shortcut": "option+e",
          "full_text_shortcut": "option+r",
          "request_timeout_seconds": 12,
          "launch_at_login": false
        }
        """

        let config = try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8))

        XCTAssertEqual(config.model, "gpt-5-mini")
        XCTAssertEqual(config.selectionShortcut.displayString, "option+e")
        XCTAssertEqual(config.fullTextShortcut.displayString, "option+r")
        XCTAssertEqual(config.requestTimeoutSeconds, 12)
    }

    func testRejectsMalformedShortcut() {
        let json = """
        {
          "model": "gpt-5-mini",
          "prompt_template": "Prompt",
          "selection_shortcut": "banana",
          "full_text_shortcut": "option+r",
          "request_timeout_seconds": 12,
          "launch_at_login": false
        }
        """

        XCTAssertThrowsError(try JSONDecoder().decode(AppConfig.self, from: Data(json.utf8)))
    }

    func testTrimsPromptAndResponseText() {
        XCTAssertEqual(PromptBuilder.instructions(from: "  prompt  "), "prompt")
        XCTAssertEqual(PromptBuilder.sanitizedOutput("  revised text  \n"), "revised text")
    }

    func testNormalizesEmDashToHyphen() {
        XCTAssertEqual(
            PromptBuilder.sanitizedOutput("hello — world", originalText: "hello - world"),
            "hello - world"
        )
    }

    func testRemovesTrailingPeriodWhenOriginalDidNotHaveOne() {
        XCTAssertEqual(
            PromptBuilder.sanitizedOutput("Revised text.", originalText: "Revised text"),
            "Revised text"
        )
        XCTAssertEqual(
            PromptBuilder.sanitizedOutput("Revised text.", originalText: "Revised text."),
            "Revised text."
        )
    }

    func testDecodesOutputTextFallback() throws {
        let json = """
        {
          "output": [
            {
              "content": [
                { "type": "output_text", "text": "Revised text" }
              ]
            }
          ]
        }
        """

        let text = try ResponsesParser.extractText(from: Data(json.utf8))
        XCTAssertEqual(text, "Revised text")
    }

    func testPrefersTopLevelOutputText() throws {
        let json = """
        {
          "output_text": "Top-level revised text",
          "output": []
        }
        """

        let text = try ResponsesParser.extractText(from: Data(json.utf8))
        XCTAssertEqual(text, "Top-level revised text")
    }

    func testResolvesSuggestionKeyActions() throws {
        let copyEvent = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [.command],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "c",
                charactersIgnoringModifiers: "c",
                isARepeat: false,
                keyCode: 8
            )
        )

        let returnEvent = try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                characters: "\r",
                charactersIgnoringModifiers: "\r",
                isARepeat: false,
                keyCode: 36
            )
        )

        XCTAssertEqual(SuggestionKeyActionResolver.action(for: copyEvent), .copyToClipboard)
        XCTAssertEqual(SuggestionKeyActionResolver.action(for: returnEvent), .accept)
    }
}
