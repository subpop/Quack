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

import Foundation
import InferenceKit
import QuackInterface

/// An event emitted by ``AgentLoop`` while streaming a response.
public enum AgentStreamEvent: Sendable, Equatable {
    /// Incremental response text.
    case delta(String)
    /// Incremental reasoning ("thinking") text.
    case reasoningDelta(String)
    /// The model requested a tool call. Emitted when the call arrives whole
    /// from the provider, before approval or execution.
    case toolCallStarted(name: String, id: String)
    /// A tool call finished executing, was denied, or failed.
    case toolCallCompleted(id: String, name: String, result: ToolResult)
    /// The terminal event. `history` is the full conversation including this
    /// run's assistant and tool messages, excluding the system prompt.
    case finished(usage: Usage, history: [Message])
}

/// Runs a multi-round inference loop with tool calling: stream a response,
/// execute any requested tool calls sequentially, feed the results back, and
/// repeat until the model responds without tool calls or the round limit is
/// reached.
///
/// The loop mirrors the streaming semantics of AgentRunKit's `Chat`:
/// per-tool timeouts with overrides, tool result truncation, approval gating
/// before execution, and per-round retry with backoff on transient provider
/// failures (never after output for that round has been emitted).
public struct AgentLoop<Context: ToolContext>: Sendable {
    /// The inference client that performs each round.
    public let client: InferenceClient

    /// The tools the model may call.
    public let tools: [any AnyTool<Context>]

    /// System prompt parts, sent as the request's system layer.
    public let systemPrompt: [String]

    /// Generation options applied to every round.
    public let options: GenerationOptions

    /// The maximum number of inference rounds.
    public let maxToolRounds: Int

    /// The default per-tool execution timeout. Tools override this via
    /// `toolTimeout`.
    public let toolTimeout: Duration

    /// The global cap on tool result characters. Tools override this via
    /// `maxResultCharacters`. `nil` disables truncation.
    public let maxToolResultCharacters: Int?

    /// Which tools require approval before execution.
    public let approvalPolicy: ToolApprovalPolicy

    /// Receives approval requests. Required when `approvalPolicy` is not
    /// `.none`. The handler may suspend while waiting for the user.
    public let approvalHandler: ToolApprovalHandler?

    /// Retry policy for transient provider failures, applied per round.
    public let retryPolicy: RetryPolicy

    public init(
        client: InferenceClient,
        tools: [any AnyTool<Context>] = [],
        systemPrompt: [String] = [],
        options: GenerationOptions = GenerationOptions(),
        maxToolRounds: Int = 10,
        toolTimeout: Duration = .seconds(30),
        maxToolResultCharacters: Int? = nil,
        approvalPolicy: ToolApprovalPolicy = .none,
        approvalHandler: ToolApprovalHandler? = nil,
        retryPolicy: RetryPolicy = RetryPolicy()
    ) {
        self.client = client
        self.tools = tools
        self.systemPrompt = systemPrompt
        self.options = options
        self.maxToolRounds = maxToolRounds
        self.toolTimeout = toolTimeout
        self.maxToolResultCharacters = maxToolResultCharacters
        self.approvalPolicy = approvalPolicy
        self.approvalHandler = approvalHandler
        self.retryPolicy = retryPolicy
    }

    /// Streams a response for a conversation.
    ///
    /// - Parameters:
    ///   - messages: the full conversation, oldest first, including the new
    ///     user message. The system prompt is supplied separately via the
    ///     loop's `systemPrompt`.
    ///   - context: the tool context passed to every tool execution.
    public func stream(
        messages: [Message],
        context: Context
    ) -> AsyncThrowingStream<AgentStreamEvent, Error> {
        precondition(
            approvalPolicy == .none || approvalHandler != nil,
            "approvalHandler is required when approvalPolicy is not .none"
        )
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await run(messages: messages, context: context, continuation: continuation)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    // MARK: - Loop

    private struct RoundOutput {
        var assistantMessage: Message
        var toolCalls: [ToolCall]
    }

    private func run(
        messages initialMessages: [Message],
        context: Context,
        continuation: AsyncThrowingStream<AgentStreamEvent, Error>.Continuation
    ) async throws {
        let toolDefinitions = try tools.map { tool in
            ToolDefinition(
                name: tool.name,
                description: tool.description,
                parametersSchema: try tool.parametersSchema.encodedJSONValue()
            )
        }

        var messages = initialMessages
        var totalUsage = Usage()

        for _ in 0 ..< maxToolRounds {
            try Task.checkCancellation()

            let round = try await streamRound(
                messages: messages,
                toolDefinitions: toolDefinitions,
                totalUsage: &totalUsage,
                continuation: continuation
            )

            messages.append(round.assistantMessage)

            if round.toolCalls.isEmpty {
                continuation.yield(.finished(usage: totalUsage, history: messages))
                return
            }

            for call in round.toolCalls {
                let result = try await resolveAndExecuteTool(call, context: context)
                let truncated = truncatedToolResult(result, toolName: call.name)
                continuation.yield(
                    .toolCallCompleted(id: call.id, name: call.name, result: truncated)
                )
                messages.append(
                    Message.toolResult(
                        callID: call.id,
                        name: call.name,
                        output: truncated.content,
                        isError: truncated.isError
                    )
                )
            }
        }

        // The round limit was reached without a tool-free response.
        continuation.yield(.finished(usage: totalUsage, history: messages))
    }

    /// Streams one inference round, retrying transient provider failures
    /// with backoff. Retries only happen while no output has been emitted
    /// for the round, so consumers never see duplicated content.
    private func streamRound(
        messages: [Message],
        toolDefinitions: [ToolDefinition],
        totalUsage: inout Usage,
        continuation: AsyncThrowingStream<AgentStreamEvent, Error>.Continuation
    ) async throws -> RoundOutput {
        let request = InferenceRequest(
            system: systemPrompt,
            messages: messages,
            tools: toolDefinitions,
            options: options
        )

        for attempt in 1 ... retryPolicy.maxAttempts {
            var emittedOutput = false
            do {
                return try await consume(
                    client.stream(request),
                    totalUsage: &totalUsage,
                    emittedOutput: &emittedOutput,
                    continuation: continuation
                )
            } catch let error as InferenceError {
                guard isRetryable(error), !emittedOutput,
                      attempt < retryPolicy.maxAttempts
                else { throw error }
            }
            try await Task.sleep(for: retryPolicy.delay(beforeAttempt: attempt + 1))
        }

        preconditionFailure("unreachable — the retry loop always returns or throws")
    }

    /// Consumes one engine stream, forwarding events to the consumer and
    /// collecting the round's assistant message and tool calls.
    private func consume(
        _ stream: AsyncThrowingStream<StreamEvent, Error>,
        totalUsage: inout Usage,
        emittedOutput: inout Bool,
        continuation: AsyncThrowingStream<AgentStreamEvent, Error>.Continuation
    ) async throws -> RoundOutput {
        var text = ""
        var thinking = ""
        var toolCalls: [ToolCall] = []
        var lastUsageEvent: Usage?

        for try await event in stream {
            switch event {
            case .textDelta(let delta):
                emittedOutput = true
                text += delta
                continuation.yield(.delta(delta))

            case .thinkingDelta(let delta):
                emittedOutput = true
                thinking += delta
                continuation.yield(.reasoningDelta(delta))

            case .toolCall(let call):
                emittedOutput = true
                toolCalls.append(call)
                continuation.yield(.toolCallStarted(name: call.name, id: call.id))

            case .usage(let usage):
                lastUsageEvent = lastUsageEvent.map { Self.sumUsage($0, usage) } ?? usage

            case .completed(let completion):
                if let usage = completion.usage ?? lastUsageEvent {
                    totalUsage = Self.sumUsage(totalUsage, usage)
                }
                let assistantMessage = completion.assistantMessage
                    ?? Message.assistant(
                        thinking: thinking.isEmpty ? nil : thinking,
                        text: text.isEmpty ? nil : text,
                        toolCalls: toolCalls
                    )
                let calls = toolCalls.isEmpty ? Self.toolCalls(in: assistantMessage) : toolCalls
                return RoundOutput(assistantMessage: assistantMessage, toolCalls: calls)
            }
        }

        throw InferenceError.decodingFailed("Stream finished without a completion event.")
    }

    // MARK: - Tool Execution

    private func resolveAndExecuteTool(
        _ call: ToolCall,
        context: Context
    ) async throws -> ToolResult {
        guard let tool = tools.first(where: { $0.name == call.name }) else {
            return .error("Error: Tool '\(call.name)' does not exist.")
        }

        if let approvalHandler,
           approvalPolicy.requiresApproval(toolName: call.name, allowlist: []) {
            let request = ToolApprovalRequest(
                toolCallId: call.id,
                toolName: call.name,
                arguments: call.arguments,
                toolDescription: tool.description
            )
            let decision = await approvalHandler(request)
            try Task.checkCancellation()
            if case .deny(let reason) = decision {
                return .error(reason ?? "Tool call was denied.")
            }
        }

        do {
            let timeout = tool.toolTimeout ?? toolTimeout
            return try await withToolTimeout(timeout, toolName: call.name) {
                try await tool.execute(arguments: Data(call.arguments.utf8), context: context)
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as ToolTimeoutError {
            return .error(error.message)
        } catch {
            return .error("Tool failed: \(error)")
        }
    }

    private func truncatedToolResult(_ result: ToolResult, toolName: String) -> ToolResult {
        let limit = tools.first(where: { $0.name == toolName })?
            .maxResultCharacters ?? maxToolResultCharacters
        return ToolResult(
            content: Self.truncate(result.content, maxCharacters: limit),
            isError: result.isError
        )
    }

    private func isRetryable(_ error: InferenceError) -> Bool {
        if case .http(let status, _, _) = error {
            return retryPolicy.isRetryable(statusCode: status)
        }
        return false
    }

    // MARK: - Helpers

    /// Sums two usage reports, preserving `nil` fields: a field that either
    /// side leaves unreported keeps the reported value instead of collapsing
    /// to zero.
    static func sumUsage(_ lhs: Usage, _ rhs: Usage) -> Usage {
        Usage(
            inputTokens: addUsageField(lhs.inputTokens, rhs.inputTokens),
            outputTokens: addUsageField(lhs.outputTokens, rhs.outputTokens),
            cacheReadTokens: addUsageField(lhs.cacheReadTokens, rhs.cacheReadTokens),
            cacheWriteTokens: addUsageField(lhs.cacheWriteTokens, rhs.cacheWriteTokens),
            reasoningTokens: addUsageField(lhs.reasoningTokens, rhs.reasoningTokens)
        )
    }

    private static func addUsageField(_ lhs: Int?, _ rhs: Int?) -> Int? {
        switch (lhs, rhs) {
        case let (l?, r?): l + r
        case let (l?, nil): l
        case let (nil, r?): r
        case (nil, nil): nil
        }
    }

    private static func toolCalls(in message: Message) -> [ToolCall] {
        message.content.compactMap { block in
            if case .toolCall(let call) = block {
                return ToolCall(id: call.id, name: call.name, arguments: call.arguments)
            }
            return nil
        }
    }

    /// Truncates tool result content, keeping the head and tail of the
    /// content separated by a truncation marker (matching AgentRunKit's
    /// behavior).
    static func truncate(_ content: String, maxCharacters: Int?) -> String {
        guard let max = maxCharacters else { return content }
        guard max > 0 else { return "" }
        guard content.count > max else { return content }
        let marker = agentLoopTruncationMarkers.first { $0.count <= max }
            ?? String(repeating: ".", count: max)
        guard marker.count < max else { return marker }
        let contentBudget = max - marker.count
        let headBudget = contentBudget * 3 / 5
        let tailBudget = contentBudget - headBudget
        return "\(content.prefix(headBudget))\(marker)\(content.suffix(tailBudget))"
    }
}

/// Truncation markers for tool results, preferred longest first.
private let agentLoopTruncationMarkers = [
    "\n\n...[truncated]...\n\n",
    "...[truncated]...",
    "[truncated]",
    "...",
]

// MARK: - Tool Timeout

private struct ToolTimeoutError: Error, CustomStringConvertible {
    let toolName: String

    var message: String { "Error: Tool '\(toolName)' timed out." }

    var description: String { message }
}

private func withToolTimeout<T: Sendable>(
    _ timeout: Duration,
    toolName: String,
    operation: @Sendable @escaping () async throws -> T
) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await operation() }
        group.addTask {
            try await Task.sleep(for: timeout)
            throw ToolTimeoutError(toolName: toolName)
        }
        guard let result = try await group.next() else {
            preconditionFailure("ThrowingTaskGroup with two tasks must yield a result")
        }
        group.cancelAll()
        return result
    }
}
