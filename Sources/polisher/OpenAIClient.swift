import Foundation

enum OpenAIClientError: LocalizedError {
    case missingAPIKey
    case invalidResponse(String)
    case server(statusCode: Int, message: String)
    case emptyOutput

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No OpenAI API key is stored in Keychain."
        case .invalidResponse(let details):
            return "OpenAI returned an unexpected response. \(details)"
        case .server(let statusCode, let message):
            return "OpenAI request failed (\(statusCode)): \(message)"
        case .emptyOutput:
            return "The model returned an empty response."
        }
    }
}

struct OpenAIClient: Sendable {
    private let session: URLSession
    private let endpoint = URL(string: "https://api.openai.com/v1/responses")!

    init(session: URLSession = .shared) {
        self.session = session
    }

    func polish(text: String, config: AppConfig, mode: ReplacementMode) async throws -> String {
        let apiKey = try KeychainService.shared.apiKey()

        let instructions = PromptBuilder.instructions(from: config.promptTemplate)
        let requestBody = ResponsesRequest(
            model: config.model,
            instructions: instructions,
            input: [
                .init(
                    role: "user",
                    content: [
                        .init(
                            type: "input_text",
                            text: "Mode: \(mode.rawValue)\n\nText:\n\(text)"
                        )
                    ]
                )
            ]
        )

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = config.requestTimeoutSeconds
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(requestBody)

        return try await send(request: request, attemptsRemaining: 2)
    }

    private func send(request: URLRequest, attemptsRemaining: Int) async throws -> String {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw OpenAIClientError.invalidResponse("Missing HTTP response metadata.")
            }

            guard (200..<300).contains(httpResponse.statusCode) else {
                let message = (try? JSONDecoder().decode(OpenAIErrorEnvelope.self, from: data).error.message) ?? "Unknown error"
                throw OpenAIClientError.server(statusCode: httpResponse.statusCode, message: message)
            }

            let text = try ResponsesParser.extractText(from: data, originalText: textFromRequestBody(request))

            guard !text.isEmpty else {
                throw OpenAIClientError.emptyOutput
            }

            return text
        } catch {
            if attemptsRemaining > 1, shouldRetry(for: error) {
                return try await send(request: request, attemptsRemaining: attemptsRemaining - 1)
            }
            throw error
        }
    }

    private func shouldRetry(for error: Error) -> Bool {
        if let urlError = error as? URLError {
            return [.timedOut, .cannotConnectToHost, .networkConnectionLost, .notConnectedToInternet].contains(urlError.code)
        }
        if case let OpenAIClientError.server(statusCode, _) = error {
            return (500..<600).contains(statusCode)
        }
        return false
    }
}

private struct ResponsesRequest: Encodable {
    let model: String
    let instructions: String
    let input: [InputMessage]

    struct InputMessage: Encodable {
        let role: String
        let content: [Content]
    }

    struct Content: Encodable {
        let type: String
        let text: String
    }
}

enum ResponsesParser {
    static func extractText(from data: Data, originalText: String? = nil) throws -> String {
        let jsonObject = try JSONSerialization.jsonObject(with: data)

        guard let root = jsonObject as? [String: Any] else {
            throw OpenAIClientError.invalidResponse("Response body was not a JSON object.")
        }

        if let outputText = root["output_text"] as? String {
            let sanitized = PromptBuilder.sanitizedOutput(outputText, originalText: originalText)
            if !sanitized.isEmpty {
                return sanitized
            }
        }

        if let outputItems = root["output"] as? [[String: Any]] {
            let flattenedText = outputItems
                .flatMap { item -> [[String: Any]] in
                    item["content"] as? [[String: Any]] ?? []
                }
                .compactMap { content -> String? in
                    guard content["type"] as? String == "output_text" else {
                        return nil
                    }
                    return content["text"] as? String
                }
                .joined(separator: "\n")

            let sanitized = PromptBuilder.sanitizedOutput(flattenedText, originalText: originalText)
            if !sanitized.isEmpty {
                return sanitized
            }
        }

        let snippet = String(decoding: data.prefix(300), as: UTF8.self)
        throw OpenAIClientError.invalidResponse("No output text was found. Response snippet: \(snippet)")
    }
}

private func textFromRequestBody(_ request: URLRequest) -> String? {
    guard
        let data = request.httpBody,
        let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let input = jsonObject["input"] as? [[String: Any]],
        let firstInput = input.first,
        let content = firstInput["content"] as? [[String: Any]],
        let firstContent = content.first,
        let text = firstContent["text"] as? String,
        let range = text.range(of: "\n\nText:\n")
    else {
        return nil
    }

    return String(text[range.upperBound...])
}

private struct OpenAIErrorEnvelope: Decodable {
    struct ErrorPayload: Decodable {
        let message: String
    }

    let error: ErrorPayload
}
