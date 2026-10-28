// Copyright 2026 Link Dupont
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import Testing
import Foundation
import InferenceKit
@testable import QuackKit

// MARK: - Test Doubles

/// An `InferenceEngine` that replays scripted rounds. When the loop requests
/// more rounds than scripted, the last round repeats.
private final class ScriptedEngine: InferenceEngine, @unchecked Sendable {
    struct Round {
        var events: [StreamEvent] = []
        var error: Error?
    }

    let model = ModelConfiguration.custom("scripted")

    private let lock = NSLock()
    private let rounds: [Round]
    private var calls = 0
    private var capturedRequests: [InferenceRequest] = []

    init(rounds: [Round]) {
        self.rounds = rounds
    }

    var callCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return calls
    }

    var requests: [InferenceRequest] {
        lock.lock()
        defer { lock.unlock() }
        return capturedRequests
    }

    func stream(_ request: InferenceRequest) -> AsyncThrowingStream<StreamEvent, Error> {
        lock.lock()
        calls += 1
        capturedRequests.append(request)
        let round = rounds[min(calls, rounds.count) - 1]
        lock.unlock()

        return AsyncThrowingStream { continuation in
            Task {
                for event in round.events {
                    continuation.yield(event)
                }
                if let error = round.error {
                    continuation.finish(throwing: error)
                } else {
                    continuation.finish()
                }
            }
        }
    }
}

/// Counts executions through a reference, so invocations are visible both from
/// the original value and from the copy boxed into `any AnyTool`.
private final class InvocationCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

private struct CountingTool: AnyTool {
    typealias Context = EmptyContext

    let name: String
    let description = "Counts invocations."
    let parametersSchema: JSONSchema = .object(properties: [:], required: [])
    let counter: InvocationCounter
    let result: String

    func execute(arguments: Data, context: EmptyContext) async throws -> ToolResult {
        counter.increment()
        return ToolResult(content: result)
    }
}

private struct SleepingTool: AnyTool {
    typealias Context = EmptyContext

    let name = "slow"
    let description = "Sleeps instead of working."
    let parametersSchema: JSONSchema = .object(properties: [:], required: [])

    func execute(arguments: Data, context: EmptyContext) async throws -> ToolResult {
        try await Task.sleep(for: .seconds(10))
        return ToolResult(content: "finally")
    }
}

// MARK: - Tests

@Suite("AgentLoop")
@MainActor
struct AgentLoopTests {
    private func collect(
        _ stream: AsyncThrowingStream<AgentStreamEvent, Error>
    ) async throws -> [AgentStreamEvent] {
        var events: [AgentStreamEvent] = []
        for try await event in stream { events.append(event) }
        return events
    }

    private func lastFinished(
        _ events: [AgentStreamEvent]
    ) -> (usage: Usage, history: [Message])? {
        guard case .finished(let usage, let history)? = events.last else { return nil }
        return (usage, history)
    }

    @Test func streamsTextDeltasAndFinishes() async throws {
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .textDelta("Hello"),
                .textDelta(" world"),
                .usage(Usage(inputTokens: 5, outputTokens: 7)),
                .completed(Completion()),
            ]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            systemPrompt: ["Be brief."]
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(events.dropLast().elementsEqual([.delta("Hello"), .delta(" world")]))
        let finished = try #require(lastFinished(events))
        #expect(finished.usage.inputTokens == 5)
        #expect(finished.usage.outputTokens == 7)
        #expect(finished.history.map(\.role) == [.user, .assistant])
    }

    @Test func forwardsSystemPromptToolsAndHistory() async throws {
        let tool = CountingTool(name: "echo", counter: InvocationCounter(), result: "echoed")
        let engine = ScriptedEngine(rounds: [
            .init(events: [.completed(Completion())]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [tool],
            systemPrompt: ["part one", "part two"]
        )

        _ = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        let request = try #require(engine.requests.last)
        #expect(request.system == ["part one", "part two"])
        #expect(request.messages.map(\.role) == [.user])
        #expect(request.tools.map(\.name) == ["echo"])
        #expect(request.tools[0].parametersSchema.objectValue != nil)
    }

    @Test func executesToolAndFeedsResultBack() async throws {
        let counter = InvocationCounter()
        let tool = CountingTool(name: "echo", counter: counter, result: "echoed")
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "echo", arguments: "{}")),
                .completed(Completion()),
            ]),
            .init(events: [
                .textDelta("done"),
                .completed(Completion()),
            ]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [tool]
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(counter.value == 1)
        #expect(engine.callCount == 2)
        #expect(events.contains(.toolCallStarted(name: "echo", id: "t1")))
        #expect(events.contains(
            .toolCallCompleted(id: "t1", name: "echo", result: ToolResult(content: "echoed"))
        ))

        let history = try #require(lastFinished(events)).history
        #expect(history.map(\.role) == [.user, .assistant, .tool, .assistant])
        guard case .toolResult(let result)? = history[2].content.first else {
            Issue.record("Expected a tool result block in history")
            return
        }
        #expect(result.callID == "t1")
        #expect(result.output == "echoed")
    }

    @Test func retriesTransientFailuresBeforeOutput() async throws {
        let engine = ScriptedEngine(rounds: [
            .init(error: InferenceError.http(status: 500, providerID: "test", message: "boom")),
            .init(events: [.textDelta("recovered"), .completed(Completion())]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            retryPolicy: RetryPolicy(
                maxAttempts: 3, baseDelay: .milliseconds(1), maxDelay: .milliseconds(5)
            )
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(engine.callCount == 2)
        #expect(events.contains(.delta("recovered")))
        #expect(lastFinished(events) != nil)
    }

    @Test func doesNotRetryAfterOutputWasEmitted() async throws {
        let engine = ScriptedEngine(rounds: [
            .init(
                events: [.textDelta("partial")],
                error: InferenceError.http(status: 500, providerID: "test", message: "boom")
            ),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            retryPolicy: RetryPolicy(
                maxAttempts: 3, baseDelay: .milliseconds(1), maxDelay: .milliseconds(5)
            )
        )

        await #expect(throws: InferenceError.self) {
            _ = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))
        }
        #expect(engine.callCount == 1)
    }

    @Test func deniedApprovalSkipsExecution() async throws {
        let counter = InvocationCounter()
        let tool = CountingTool(name: "dangerous", counter: counter, result: "ran")
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "dangerous", arguments: "{}")),
                .completed(Completion()),
            ]),
            .init(events: [.textDelta("ok"), .completed(Completion())]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [tool],
            approvalPolicy: .allTools,
            approvalHandler: { _ in .deny(reason: "Denied by user.") }
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(counter.value == 0)
        #expect(events.contains(
            .toolCallCompleted(
                id: "t1", name: "dangerous",
                result: ToolResult(content: "Denied by user.", isError: true)
            )
        ))

        let history = try #require(lastFinished(events)).history
        guard case .toolResult(let result)? = history[2].content.first else {
            Issue.record("Expected denied tool result in history")
            return
        }
        #expect(result.isError)
        #expect(result.output == "Denied by user.")
    }

    @Test func finishesWhenMaxToolRoundsReached() async throws {
        let counter = InvocationCounter()
        let tool = CountingTool(name: "echo", counter: counter, result: "echoed")
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "echo", arguments: "{}")),
                .completed(Completion()),
            ]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [tool],
            maxToolRounds: 2
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(engine.callCount == 2)
        #expect(counter.value == 2)
        // user, assistant(tool), tool, assistant(tool), tool
        #expect(try #require(lastFinished(events)).history.count == 5)
    }

    @Test func unknownToolProducesFeedbackError() async throws {
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "missing", arguments: "{}")),
                .completed(Completion()),
            ]),
            .init(events: [.textDelta("ok"), .completed(Completion())]),
        ])
        let loop = AgentLoop<EmptyContext>(client: InferenceClient(engine: engine))

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(events.contains(
            .toolCallCompleted(
                id: "t1", name: "missing",
                result: ToolResult(content: "Error: Tool 'missing' does not exist.", isError: true)
            )
        ))
    }

    @Test func toolTimesOutWithFeedbackError() async throws {
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "slow", arguments: "{}")),
                .completed(Completion()),
            ]),
            .init(events: [.textDelta("ok"), .completed(Completion())]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [SleepingTool()],
            toolTimeout: .milliseconds(20)
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        #expect(events.contains(
            .toolCallCompleted(
                id: "t1", name: "slow",
                result: ToolResult(content: "Error: Tool 'slow' timed out.", isError: true)
            )
        ))
    }

    @Test func usageSumsAcrossRoundsPreservingNilFields() async throws {
        let tool = CountingTool(name: "echo", counter: InvocationCounter(), result: "echoed")
        let engine = ScriptedEngine(rounds: [
            .init(events: [
                .toolCall(ToolCall(id: "t1", name: "echo", arguments: "{}")),
                .completed(Completion(usage: Usage(inputTokens: 5, outputTokens: 2))),
            ]),
            .init(events: [
                .textDelta("ok"),
                .completed(Completion(usage: Usage(inputTokens: 11, outputTokens: 3, reasoningTokens: 1))),
            ]),
        ])
        let loop = AgentLoop<EmptyContext>(
            client: InferenceClient(engine: engine),
            tools: [tool]
        )

        let events = try await collect(loop.stream(messages: [.user("hi")], context: EmptyContext()))

        let usage = try #require(lastFinished(events)).usage
        #expect(usage.inputTokens == 16)
        #expect(usage.outputTokens == 5)
        #expect(usage.reasoningTokens == 1)
    }

    // MARK: - Truncation

    @Test func truncatePassthrough() {
        #expect(AgentLoop<EmptyContext>.truncate("short", maxCharacters: nil) == "short")
        #expect(AgentLoop<EmptyContext>.truncate("short", maxCharacters: 100) == "short")
        #expect(AgentLoop<EmptyContext>.truncate("whatever", maxCharacters: 0) == "")
    }

    @Test func truncateKeepsHeadAndTail() {
        let long = String(repeating: "a", count: 100) + String(repeating: "b", count: 100)
        // Marker "..."; content budget 7 split 3/5 head, 2/5 tail.
        #expect(AgentLoop<EmptyContext>.truncate(long, maxCharacters: 10) == "aaaa...bbb")
    }

    @Test func truncateFallsBackToDots() {
        #expect(AgentLoop<EmptyContext>.truncate("abcdef", maxCharacters: 1) == ".")
    }
}
