@testable import ApelinAgentWorker
import ApelinProtocol
import Foundation
import KWWKAI
import Testing

@Suite("Abyss Responses 配置与请求", .serialized, .timeLimit(.minutes(1)))
struct AbyssResponsesProviderTests {
    private static let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII="

    @Test
    func configuration() async throws {
        for provider in [AgentProvider.openAICompatible, .openAICompatibleEndpoint(2)] {
            for api in AbyssResponsesAPIProtocol.allCases {
                let fields: [AgentSignInField: String] = [.apiKey: "test-only", .baseURL: "https://relay.invalid/v1", .defaultModel: "vision-model", .apiProtocol: api.rawValue]
                let accepted = try AccountDesk.validated(fields, for: provider)
                let credentials = AccountDesk.apiKeyCredentials(accepted)
                #expect(credentials.extras["apiProtocol"] == .string(api.rawValue))
                let source = DeliveredCredentialSource([provider.storeID: credentials])
                let resolved = try await ProviderResolver.resolve(.stored(storeID: provider.storeID, model: nil), credentials: source)
                #expect(resolved.model.api == api.rawValue && resolved.model.input.contains(.image))
                let auth = try await resolved.authResolver?(resolved.model, nil)
                #expect(auth?.token == "test-only")
                let desk = AccountDesk(store: source)
                let saved = try await desk.apiConfiguration(for: provider)
                #expect(saved.values["apiProtocol"] == api.rawValue)
            }
            let legacy = AccountDesk.apiKeyCredentials([.apiKey: "legacy", .baseURL: "https://relay.invalid/v1", .defaultModel: "legacy-model"])
            let source = DeliveredCredentialSource([provider.storeID: legacy])
            let resolved = try await ProviderResolver.resolve(.stored(storeID: provider.storeID, model: nil), credentials: source)
            #expect(resolved.model.api == "openai-completions")
            #expect(throws: ApelinError.self) {
                try AccountDesk.validated([.apiKey: "test", .baseURL: "https://relay.invalid", .defaultModel: "m", .apiProtocol: "unknown"], for: provider)
            }
        }
    }

    @Test
    func streamedToolRoundTripAndImages() async throws {
        let credentials = AccountDesk.apiKeyCredentials([.apiKey: "test-only", .baseURL: "https://relay.invalid/v1/", .defaultModel: "vision-model", .apiProtocol: "openai-responses"])
        let resolved = try await ProviderResolver.resolve(.openAICompatible(model: "vision-model"), credentials: DeliveredCredentialSource([CredentialProviderID.openAICompatible: credentials]))
        let client = AbyssResponsesCapture()
        let provider = OpenAIResponsesProvider(client: client, webSocketClient: nil)
        let image = ImageContent(data: Self.png, mimeType: "image/png")
        var context = Context(messages: [.user(UserMessage(content: [.text(TextContent(text: "Read this image.")), .image(image)]))])
        context.tools = [Tool(name: "inspect", description: "Inspect a fixture", parameters: ["type": "object", "properties": ["path": ["type": "string"]]])]
        let auth = try await resolved.authResolver?(resolved.model, nil)
        let options = StreamOptions(maxTokens: 128, resolvedAuth: auth, verbose: false)
        let first = provider.stream(model: resolved.model, context: context, options: options)
        for await _ in first {}
        let callMessage = await first.result()
        #expect(callMessage.stopReason == .toolUse)
        let calls = callMessage.content.compactMap { block -> ToolCall? in
            if case let .toolCall(call) = block { return call }; return nil
        }
        let call = try #require(calls.first)
        #expect(call.name == "inspect" && call.id == "call_1" && call.arguments["path"] == "fixture")
        context.messages.append(.assistant(callMessage))
        context.messages.append(.toolResult(ToolResultMessage(toolCallId: call.id, toolName: call.name, content: [.text(TextContent(text: "found")), .image(image)])))
        context.messages.append(.user(UserMessage(text: "Explain the result.")))
        let second = provider.stream(model: resolved.model, context: context, options: options)
        for await _ in second {}
        let answer = await second.result()
        #expect(answer.stopReason == .stop)
        #expect(answer.content.contains { if case let .text(t) = $0 { return t.text == "OK" }; return false })
        let requests = await client.requests
        try #require(requests.count == 2)
        for request in requests {
            #expect(request.url.absoluteString == "https://relay.invalid/v1/responses")
            #expect(request.headers["Authorization"] == "Bearer test-only")
            #expect(request.body["model"] as? String == "vision-model" && request.body["stream"] as? Bool == true)
            #expect(request.body["messages"] == nil && request.body["store"] as? Bool == false)
            let tools = try #require(request.body["tools"] as? [[String: Any]])
            #expect(tools.first?["name"] as? String == "inspect" && tools.first?["strict"] as? Bool == false)
        }
        let input = try #require(requests[1].body["input"] as? [[String: Any]])
        #expect(input.contains { $0["type"] as? String == "function_call" && $0["call_id"] as? String == call.id })
        #expect(input.contains { $0["type"] as? String == "function_call_output" && $0["call_id"] as? String == call.id && $0["output"] as? String == "found" })
        let images = input.flatMap { $0["content"] as? [[String: Any]] ?? [] }.filter { $0["type"] as? String == "input_image" }
        #expect(images.count == 2 && images.allSatisfy { $0["image_url"] as? String == "data:image/png;base64," + Self.png })
    }
}

/// 只捕获合成请求；不联网、不读取真实凭据。按单字节切片覆盖 SSE 跨数据块解析。
private actor AbyssResponsesCapture: HTTPClient {
    struct Request: Sendable {
        var url: URL
        var headers: [String: String]
        var data: Data
        var body: [String: Any] { (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:] }
    }
    var requests: [Request] = []

    func stream(url: URL, method: String, headers: [String: String], body: Data?, cancellation _: CancellationHandle?) async throws -> (HTTPURLResponse, AsyncThrowingStream<Data, Error>) {
        #expect(method == "POST")
        requests.append(Request(url: url, headers: headers, data: try #require(body)))
        let events: [String]
        if requests.count == 1 {
            events = [
                #"{"type":"response.created","response":{"id":"resp_1"}}"#,
                #"{"type":"response.output_item.added","output_index":0,"item":{"type":"function_call","id":"fc_1","call_id":"call_1","name":"inspect","arguments":""}}"#,
                #"{"type":"response.function_call_arguments.delta","output_index":0,"delta":"{\"path\":"}"#,
                #"{"type":"response.function_call_arguments.delta","output_index":0,"delta":"\"fixture\"}"}"#,
                #"{"type":"response.output_item.done","output_index":0,"item":{"type":"function_call","id":"fc_1","call_id":"call_1","name":"inspect","arguments":"{\"path\":\"fixture\"}"}}"#,
                #"{"type":"response.completed","response":{"id":"resp_1","status":"completed","usage":{"input_tokens":4,"output_tokens":3}}}"#,
            ]
        } else {
            events = [
                #"{"type":"response.created","response":{"id":"resp_2"}}"#,
                #"{"type":"response.output_item.added","output_index":0,"item":{"type":"message","id":"msg_2","role":"assistant","content":[]}}"#,
                #"{"type":"response.content_part.added","output_index":0,"content_index":0,"part":{"type":"output_text","text":""}}"#,
                #"{"type":"response.output_text.delta","output_index":0,"content_index":0,"delta":"OK"}"#,
                #"{"type":"response.completed","response":{"id":"resp_2","status":"completed","usage":{"input_tokens":8,"output_tokens":2}}}"#,
            ]
        }
        let bytes = Data(events.map { "data: \($0)\n\n" }.joined().utf8)
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "text/event-stream"]))
        return (response, AsyncThrowingStream { continuation in
            for byte in bytes { continuation.yield(Data([byte])) }
            continuation.finish()
        })
    }
}
