import Foundation
import Testing

@testable import MyNextMovie

/// The answer of llama-server, with the filters as text in `content`.
private func chatAnswer(content: String) throws -> Data {
    let answer: [String: Any] = [
        "choices": [["message": ["role": "assistant", "content": content]]]
    ]
    return try JSONSerialization.data(withJSONObject: answer)
}

private func requestJSON(wish: String) throws -> [String: Any] {
    let body = try localModelRequestBody(wish: wish)
    return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
}

struct LocalModelTests {
    @Test func decodesFiltersFromTheChatAnswer() throws {
        let content = """
            {"genreIds": [35], "fromYear": 1990, "toYear": 1999,
             "people": ["Keanu Reeves"], "keywords": [], "title": ""}
            """

        let filters = try decodeLocalModelFilters(try chatAnswer(content: content))

        #expect(filters.genreIds == [genreIdComedy])
        #expect(filters.people == ["Keanu Reeves"])
        #expect(filters.fromYear == 1990)
    }

    @Test func answerWithoutFiltersIsAnError() throws {
        let answer = try chatAnswer(content: "Here are some movies you might like!")

        #expect(throws: LocalModelError.self) { try decodeLocalModelFilters(answer) }
    }

    @Test func answerWithoutChoicesIsAnError() {
        let answer = Data(#"{"choices": []}"#.utf8)

        #expect(throws: LocalModelError.self) { try decodeLocalModelFilters(answer) }
    }

    @Test func timeoutIsNotAStoppedServer() {
        let timeout = localModelConnectionMessage(URLError(.timedOut))
        let stopped = localModelConnectionMessage(URLError(.cannotConnectToHost))

        #expect(timeout == "The local model took too long to answer. Try again.")
        #expect(stopped == "The local model is not running. Start llama-server.")
    }

    @Test func requestSendsTheWishAndTheSchema() throws {
        let request = try requestJSON(wish: "coś lekkiego z Keanu z lat 90")

        let messages = try #require(request["messages"] as? [[String: String]])
        #expect(messages.count == 2)
        #expect(messages[0]["role"] == "system")
        #expect(messages[1] == ["role": "user", "content": "coś lekkiego z Keanu z lat 90"])
        #expect(request["temperature"] as? Int == 0)
        #expect(request["max_tokens"] as? Int == localModelMaxAnswerTokens)
        let format = try #require(request["response_format"] as? [String: Any])
        let schemaPart = try #require(format["json_schema"] as? [String: Any])
        let schema = try #require(schemaPart["schema"] as? [String: Any])
        let required = try #require(schema["required"] as? [String])
        #expect(format["type"] as? String == "json_schema")
        #expect(required == ["genreIds", "fromYear", "toYear", "people", "keywords", "title"])
    }

    @Test func instructionsListEveryGenre() {
        let instructions = localModelInstructions()

        for genre in genreTable {
            #expect(instructions.contains("\(genre.id) \(genre.name)"))
        }
        #expect(instructions.contains("\"Keanu\" is \"Keanu Reeves\""))
    }
}
