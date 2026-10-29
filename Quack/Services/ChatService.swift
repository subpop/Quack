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
import os
import SwiftData
import Observation
import InferenceKit

@Observable
@MainActor
public final class ChatService: ChatServiceProtocol {
    // MARK: - Streaming State

    public var streamingContent: String = ""
    public var streamingReasoning: String = ""
    public var isStreaming: Bool = false
    public var streamingError: String?
    public var activeToolCalls: [ActiveToolCall] = []
    public var streamingSessionID: UUID?

    /// Ordered segments representing the interleaved sequence of text and tool
    /// calls as they arrive during streaming.
    public var streamingSegments: [StreamingSegment] = []

    /// Tracks which session an error belongs to, independently of streaming state.
    /// Unlike `streamingSessionID`, this is not cleared when streaming ends,
    /// allowing the error banner to persist until the user sends a new message.
    public var errorSessionID: UUID?

    private var streamTask: Task<Void, Never>?
    private var streamedInputTokens: Int?
    private var streamedOutputTokens: Int?
    private var streamedReasoningTokens: Int?

    /// Signposter for measuring streaming markdown rendering performance.
    private static let signposter = OSSignposter(
        subsystem: "app.subpop.Quack",
        category: .pointsOfInterest
    )

    /// Active signpost interval state for the current streaming session.
    private var streamIntervalState: OSSignpostIntervalState?

    /// The complete message history returned by the `.finished` event.
    /// Used during finalization to persist intermediate assistant/tool messages.
    private var finishedHistory: [Message]?

    /// The tool call ID currently awaiting user approval, if any.
    /// Used by the UI to scroll to and highlight the pending approval.
    public var pendingApprovalToolCallID: String?

    /// Per-tool-call approval continuations, keyed by tool call ID.
    /// Each entry suspends the agent loop's approval handler until the
    /// user approves or denies the tool call.
    private var approvalContinuations: [String: CheckedContinuation<ToolApprovalDecision, Never>] = [:]

    /// Optional notification service for alerting the user when a tool approval
    /// is pending and the app is not frontmost.
    /// Set this to a NotificationService instance from the app layer.
    public var notificationService: AnyObject?

    /// Optional closure that generates a short title from a user message.
    /// Set this from the app layer to use on-device Foundation Models.
    /// Falls back to simple truncation when not set.
    public var titleGenerator: (@MainActor @Sendable (String) async -> String)?

    /// Optional closure that generates a brief summary from a user message.
    /// Set this from the app layer to use on-device Foundation Models.
    public var summaryGenerator: (@MainActor @Sendable (String) async -> String)?

    /// Optional closure that generates a brief summary of a completed tool call.
    /// Receives (toolName, arguments, result) and returns a short summary phrase.
    /// Set this from the app layer to use on-device Foundation Models.
    public var toolCallSummaryGenerator: (@MainActor @Sendable (String, String?, String?) async -> String?)?

    /// Optional closure that generates a structured summary for context compaction.
    /// Receives an array of (role, content) tuples and returns a summary string.
    /// Set this from the app layer to use on-device Foundation Models.
    public var conversationSummaryGenerator: (@MainActor @Sendable ([(role: String, content: String)]) async -> String)?

    /// Optional skill service for composing skills into the system prompt.
    /// Set this from the app layer after creating the SkillService.
    public var skillService: (any SkillServiceProtocol)?

    // MARK: - Init

    public init() {}

    // MARK: - System Prompt Assembly

    /// Assembles the complete system prompt from all layers:
    ///
    /// 1. **Provider-specific default prompt** — always prepended based on the
    ///    resolved ``ProviderProfile``.
    /// 2. **User's custom system prompt** — from the session (if any).
    /// 3. **Skills** — via ``SkillServiceProtocol/composedSystemPrompt(basePrompt:alwaysEnabledSkillNames:)``.
    /// 4. **Instruction files** — project-level AGENTS.md/CLAUDE.md discovered
    ///    by walking up from the working directory.
    /// 5. **Environment block** — working directory, git status, platform, date.
    ///
    /// This replaces the duplicated prompt assembly that previously existed in
    /// both ``sendMessage(_:in:modelContext:providerService:profiles:tools:)``
    /// and ``resubmitMessage(_:in:modelContext:providerService:profiles:tools:)``.
    private func assembleSystemPrompt(
        session: ChatSession,
        profile: ProviderProfile
    ) -> String {
        // Layer 1: Provider-specific default prompt
        let providerPrompt = ProviderPromptService.prompt(for: profile)

        // Layer 2: User's custom system prompt
        let userPrompt = session.systemPrompt

        // Combine provider prompt + user prompt as the base for skill composition.
        // The provider prompt always comes first; user prompt is layered on top.
        let combinedBase: String
        if let userPrompt, !userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            combinedBase = providerPrompt + "\n\n" + userPrompt
        } else {
            combinedBase = providerPrompt
        }

        // Layer 3: Skills — compose catalog and always-enabled skill content
        let alwaysEnabled = session.alwaysEnabledSkillNames ?? []
        var systemPrompt = skillService?.composedSystemPrompt(
            basePrompt: combinedBase,
            alwaysEnabledSkillNames: alwaysEnabled
        ) ?? combinedBase

        // Layer 4: Instruction files (AGENTS.md / CLAUDE.md)
        if let instructions = InstructionFileService.loadInstructions(
            workingDirectory: session.workingDirectory
        ) {
            systemPrompt += "\n\n" + instructions
        }

        // Layer 5: Environment block
        let envBlock = buildEnvironmentBlock(workingDirectory: session.workingDirectory)
        systemPrompt += envBlock

        return systemPrompt
    }

    // MARK: - Send Message

    public func sendMessage(
        _ text: String,
        attachments: [Attachment],
        in session: ChatSession,
        modelContext: ModelContext,
        providerService: any ProviderServiceProtocol,
        profiles: [ProviderProfile],
        tools: [any AnyTool<QuackToolContext>],
        approvalPolicy: ToolApprovalPolicy
    ) {
        guard let providerService = providerService as? ProviderService else { return }

        // Cancel any existing stream
        stopStreaming()

        // Create and persist user message
        let userRecord = ChatMessageRecord(
            role: .user,
            content: text,
            attachmentsJSON: encodeAttachments(attachments)
        )
        userRecord.session = session
        session.messages.append(userRecord)
        session.updatedAt = Date()
        try? modelContext.save()

        // Auto-generate title and summary from first message using on-device Foundation Model
        if session.messages.count == 1 {
            let sessionID = session.id
            let messageText = text
            Task { @MainActor in
                let title: String
                if let generator = self.titleGenerator {
                    title = await generator(messageText)
                } else {
                    var t = String(messageText.prefix(50))
                    if messageText.count > 50 { t += "..." }
                    title = t
                }
                let summary: String?
                if let generator = self.summaryGenerator {
                    summary = await generator(messageText)
                } else {
                    var s = String(messageText.prefix(80))
                    if messageText.count > 80 { s += "..." }
                    summary = s
                }
                // Re-fetch session to avoid stale reference
                let descriptor = FetchDescriptor<ChatSession>(
                    predicate: #Predicate { $0.id == sessionID }
                )
                if let session = try? modelContext.fetch(descriptor).first {
                    session.title = title
                    session.summary = summary
                    try? modelContext.save()
                }
            }
        }

        // Reset streaming state early so UI reflects loading
        streamingContent = ""
        streamingReasoning = ""
        streamingError = nil
        errorSessionID = nil
        activeToolCalls = []
        streamingSegments = []
        streamedInputTokens = nil
        streamedOutputTokens = nil
        streamedReasoningTokens = nil
        finishedHistory = nil
        isStreaming = true
        streamingSessionID = session.id

        let sessionID = session.id

        streamTask = Task { [weak self] in
            do {
                // Pre-load MLX model if needed (no-op for other providers).
                // This must happen inside the Task so it can be async and
                // show loading progress in the UI.
                try await providerService.prepareMLXModel(
                    for: session,
                    profiles: profiles
                )
            } catch {
                await MainActor.run {
                    self?.streamingError = "Failed to load MLX model: \(error.localizedDescription)"
                    self?.errorSessionID = sessionID
                    self?.isStreaming = false
                    self?.streamingSessionID = nil
                }
                return
            }

            // Build the client (resolves credentials; the MLX container is now cached)
            guard let client = await providerService.makeClient(
                for: session,
                profiles: profiles
            ) else {
                await MainActor.run {
                    self?.streamingError = "No provider configured. Set up a provider in Settings."
                    self?.errorSessionID = sessionID
                    self?.isStreaming = false
                    self?.streamingSessionID = nil
                }
                return
            }

            // Convert history to InferenceKit messages. The history includes
            // the user message persisted above; system records ride along as
            // system prompt parts.
            let (recordSystemParts, history) = MessageConverter.toMessages(session.sortedMessages)

            // Resolve the provider profile for prompt selection
            let profile = providerService.resolvedProfile(
                for: session, profiles: profiles
            )

            // Apply context window management: compaction then windowing
            var systemParts = recordSystemParts
            var messages = history
            if let self {
                let compacted = await self.compactHistoryIfNeeded(
                    messages, systemParts: systemParts, session: session,
                    contextWindow: providerService.effectiveContextWindow(for: session, profiles: profiles),
                    modelContext: modelContext
                )
                systemParts = compacted.systemParts
                messages = self.applyMaxMessagesWindow(compacted.messages, session: session)
            }

            // Assemble the full system prompt (provider + user + skills + instructions + env),
            // followed by the history's system parts (e.g. compaction summaries).
            let systemPrompt: [String] = if let profile, let self {
                [self.assembleSystemPrompt(session: session, profile: profile)] + systemParts
            } else {
                systemParts
            }

            // Resolve max tool rounds (default 10 matches the agent loop)
            let maxToolRounds = session.maxToolRounds ?? 10

            // Build generation options and retry policy from the session and profile
            let options: GenerationOptions
            let retryPolicy: RetryPolicy
            if let profile {
                options = providerService.makeGenerationOptions(
                    for: session, profile: profile, model: client.model
                )
                retryPolicy = providerService.makeRetryPolicy(for: profile)
            } else {
                options = GenerationOptions()
                retryPolicy = RetryPolicy()
            }

            // Create the agent loop with approval policy and stream
            let toolContext = QuackToolContext(workingDirectory: session.workingDirectory)
            let approvalHandler = self?.makeApprovalHandler()
            let loop = AgentLoop<QuackToolContext>(
                client: client,
                tools: tools,
                systemPrompt: systemPrompt,
                options: options,
                maxToolRounds: maxToolRounds,
                approvalPolicy: approvalPolicy,
                approvalHandler: approvalHandler,
                retryPolicy: retryPolicy
            )

            do {
                let stream = loop.stream(messages: messages, context: toolContext)

                for try await event in stream {
                    guard !Task.isCancelled else { break }
                    self?.handleStreamEvent(event, sessionID: sessionID)
                }
            } catch {
                await MainActor.run {
                    self?.streamingError = error.localizedDescription
                    self?.errorSessionID = sessionID
                }
            }

            // Finalize: persist the assistant message
            await MainActor.run {
                self?.finalizeStream(sessionID: sessionID, modelContext: modelContext)
            }
        }
    }

    public func stopStreaming() {
        // Cancel any pending approval continuations
        for (_, continuation) in approvalContinuations {
            continuation.resume(returning: .deny(reason: "Streaming was stopped."))
        }
        approvalContinuations.removeAll()
        pendingApprovalToolCallID = nil

        streamTask?.cancel()
        streamTask = nil
        isStreaming = false
        streamingSessionID = nil
    }

    public func dismissError() {
        streamingError = nil
        errorSessionID = nil
    }

    /// Builds the approval handler that suspends until the user responds.
    /// The continuation must be stored before updating UI state to
    /// avoid a race where the user taps Allow before the continuation
    /// is available.
    private func makeApprovalHandler() -> ToolApprovalHandler {
        { [weak self] request in
            await withCheckedContinuation { continuation in
                Task { @MainActor in
                    self?.approvalContinuations[request.toolCallId] = continuation
                    self?.handleApprovalRequest(request)
                }
            }
        }
    }

    /// Called internally from the approval handler when a tool call requires
    /// user approval, to set up the UI state. The actual suspension happens
    /// in the handler returned by ``makeApprovalHandler()``.
    private func handleApprovalRequest(_ request: ToolApprovalRequest) {
        // Update the tool call state to pendingApproval
        if let index = activeToolCalls.firstIndex(where: { $0.id == request.toolCallId }) {
            activeToolCalls[index].state = .pendingApproval(
                arguments: request.arguments,
                description: request.toolDescription
            )
        }
        pendingApprovalToolCallID = request.toolCallId

        // Send notification if app is not frontmost
        if let ns = notificationService as? any NotificationServiceProtocol {
            ns.showToolApprovalNotification(toolName: request.toolName)
        }
    }

    /// User approved the pending tool call.
    public func approveToolCall(id: String) {
        approvalContinuations[id]?.resume(returning: .approve)
        approvalContinuations.removeValue(forKey: id)
        if pendingApprovalToolCallID == id {
            pendingApprovalToolCallID = nil
        }
        // Transition back to running state
        if let index = activeToolCalls.firstIndex(where: { $0.id == id }) {
            activeToolCalls[index].state = .running
        }
        if let ns = notificationService as? any NotificationServiceProtocol {
            ns.clearToolApprovalNotification()
        }
    }

    /// User denied the pending tool call.
    public func denyToolCall(id: String) {
        approvalContinuations[id]?.resume(returning: .deny(reason: "Denied by user."))
        approvalContinuations.removeValue(forKey: id)
        if pendingApprovalToolCallID == id {
            pendingApprovalToolCallID = nil
        }
        // Transition to denied state
        if let index = activeToolCalls.firstIndex(where: { $0.id == id }) {
            activeToolCalls[index].state = .denied(reason: "Denied by user.")
        }
        if let ns = notificationService as? any NotificationServiceProtocol {
            ns.clearToolApprovalNotification()
        }
    }

    // MARK: - Context Management

    public func compactConversation(
        in session: ChatSession,
        modelContext: ModelContext,
        providerService: any ProviderServiceProtocol,
        profiles: [ProviderProfile]
    ) async {
        guard let providerService = providerService as? ProviderService else { return }

        let (systemParts, messages) = MessageConverter.toMessages(session.sortedMessages)
        guard messages.count > 2 else { return }

        // Manual compaction needs a target budget even when the model's
        // context window is unknown; automatic compaction stays off then.
        let contextWindowSize = providerService.effectiveContextWindow(for: session, profiles: profiles) ?? 128_000

        _ = await performCompaction(
            messages,
            systemParts: systemParts,
            session: session,
            targetTokenBudget: Int(Double(contextWindowSize) * 0.4),
            modelContext: modelContext
        )
    }

    public func regenerateLastResponse(
        in session: ChatSession,
        modelContext: ModelContext,
        providerService: any ProviderServiceProtocol,
        profiles: [ProviderProfile],
        tools: [any AnyTool<QuackToolContext>],
        approvalPolicy: ToolApprovalPolicy
    ) {
        // Remove all assistant and tool messages after the last user message.
        // With multi-turn tool loops, there may be multiple assistant + tool
        // messages forming a single response.
        let sorted = session.sortedMessages
        if let lastUserIndex = sorted.lastIndex(where: { $0.role == .user }) {
            let messagesToDelete = sorted.suffix(from: sorted.index(after: lastUserIndex))
            for msg in messagesToDelete {
                session.messages.removeAll { $0.id == msg.id }
                modelContext.delete(msg)
            }
        }

        // Re-send the last user message
        if let lastUser = session.sortedMessages.last(where: { $0.role == .user }) {
            let attachments = decodeAttachments(from: lastUser.attachmentsJSON)
            sendMessage(
                lastUser.content,
                attachments: attachments,
                in: session,
                modelContext: modelContext,
                providerService: providerService,
                profiles: profiles,
                tools: tools,
                approvalPolicy: approvalPolicy
            )
        }
    }

    /// Resubmit a specific user message: delete the assistant response immediately
    /// following it (and any associated tool messages), then re-send the user message
    /// to regenerate a fresh response.
    public func resubmitMessage(
        _ message: ChatMessageRecord,
        in session: ChatSession,
        modelContext: ModelContext,
        providerService: any ProviderServiceProtocol,
        profiles: [ProviderProfile],
        tools: [any AnyTool<QuackToolContext>],
        approvalPolicy: ToolApprovalPolicy
    ) {
        guard let providerService = providerService as? ProviderService else { return }
        guard message.role == .user else { return }

        let sorted = session.sortedMessages
        guard let messageIndex = sorted.firstIndex(where: { $0.id == message.id }) else { return }

        // Collect all messages after this user message up to (but not including)
        // the next user message — these are the assistant/tool responses to remove.
        var messagesToDelete: [ChatMessageRecord] = []
        for i in (messageIndex + 1)..<sorted.count {
            let msg = sorted[i]
            if msg.role == .user { break }
            messagesToDelete.append(msg)
        }

        // Delete the response messages
        for msg in messagesToDelete {
            session.messages.removeAll { $0.id == msg.id }
            modelContext.delete(msg)
        }
        try? modelContext.save()

        // Re-send the user message content (without creating a duplicate user message)
        stopStreaming()

        streamingContent = ""
        streamingReasoning = ""
        streamingError = nil
        errorSessionID = nil
        activeToolCalls = []
        streamingSegments = []
        streamedInputTokens = nil
        streamedOutputTokens = nil
        streamedReasoningTokens = nil
        finishedHistory = nil
        isStreaming = true
        streamingSessionID = session.id

        let sessionID = session.id

        streamTask = Task { [weak self] in
            do {
                // Pre-load MLX model if needed
                try await providerService.prepareMLXModel(
                    for: session,
                    profiles: profiles
                )
            } catch {
                await MainActor.run {
                    self?.streamingError = "Failed to load MLX model: \(error.localizedDescription)"
                    self?.errorSessionID = sessionID
                    self?.isStreaming = false
                    self?.streamingSessionID = nil
                }
                return
            }

            guard let client = await providerService.makeClient(
                for: session,
                profiles: profiles
            ) else {
                await MainActor.run {
                    self?.streamingError = "No provider configured. Set up a provider in Settings."
                    self?.errorSessionID = sessionID
                    self?.isStreaming = false
                    self?.streamingSessionID = nil
                }
                return
            }

            // Build history up to and including the resubmitted user message
            let updatedSorted = session.sortedMessages
            let (recordSystemParts, history) = MessageConverter.toMessages(updatedSorted)

            // Resolve the provider profile for prompt selection
            let profile = providerService.resolvedProfile(
                for: session, profiles: profiles
            )

            // Apply context window management: compaction then windowing
            var systemParts = recordSystemParts
            var messages = history
            if let self {
                let compacted = await self.compactHistoryIfNeeded(
                    messages, systemParts: systemParts, session: session,
                    contextWindow: providerService.effectiveContextWindow(for: session, profiles: profiles),
                    modelContext: modelContext
                )
                systemParts = compacted.systemParts
                messages = self.applyMaxMessagesWindow(compacted.messages, session: session)
            }

            // Assemble the full system prompt (provider + user + skills + instructions + env),
            // followed by the history's system parts (e.g. compaction summaries).
            let systemPrompt: [String] = if let profile, let self {
                [self.assembleSystemPrompt(session: session, profile: profile)] + systemParts
            } else {
                systemParts
            }

            // Resolve max tool rounds (default 10 matches the agent loop)
            let maxToolRounds = session.maxToolRounds ?? 10

            let options: GenerationOptions
            let retryPolicy: RetryPolicy
            if let profile {
                options = providerService.makeGenerationOptions(
                    for: session, profile: profile, model: client.model
                )
                retryPolicy = providerService.makeRetryPolicy(for: profile)
            } else {
                options = GenerationOptions()
                retryPolicy = RetryPolicy()
            }

            let toolContext = QuackToolContext(workingDirectory: session.workingDirectory)
            let approvalHandler = self?.makeApprovalHandler()
            let loop = AgentLoop<QuackToolContext>(
                client: client,
                tools: tools,
                systemPrompt: systemPrompt,
                options: options,
                maxToolRounds: maxToolRounds,
                approvalPolicy: approvalPolicy,
                approvalHandler: approvalHandler,
                retryPolicy: retryPolicy
            )

            do {
                let stream = loop.stream(messages: messages, context: toolContext)

                for try await event in stream {
                    guard !Task.isCancelled else { break }
                    self?.handleStreamEvent(event, sessionID: sessionID)
                }
            } catch {
                await MainActor.run {
                    self?.streamingError = error.localizedDescription
                    self?.errorSessionID = sessionID
                }
            }

            await MainActor.run {
                self?.finalizeStream(sessionID: sessionID, modelContext: modelContext)
            }
        }
    }

    // MARK: - Private

    private func handleStreamEvent(_ event: AgentStreamEvent, sessionID: UUID) {
        // Begin the stream interval on the first event if needed.
        if streamIntervalState == nil {
            streamIntervalState = Self.signposter.beginInterval(
                "streamSession",
                id: Self.signposter.makeSignpostID()
            )
        }

        switch event {
        case .delta(let text):
            let totalChars = self.streamingContent.count + text.count
            Self.signposter.emitEvent("streamDelta", "\(text.count) chars, total \(totalChars)")
            streamingContent += text

            // Append to the last text segment, or create a new one.
            if case .text(let existing) = streamingSegments.last {
                streamingSegments[streamingSegments.count - 1] = .text(existing + text)
            } else {
                streamingSegments.append(.text(text))
            }

        case .reasoningDelta(let text):
            streamingReasoning += text

        case .toolCallStarted(let name, let id):
            activeToolCalls.append(ActiveToolCall(id: id, name: name, state: .running))
            streamingSegments.append(.toolCall(id: id))

        case .toolCallCompleted(let id, let name, let result):
            if let index = activeToolCalls.firstIndex(where: { $0.id == id }) {
                activeToolCalls[index].state = result.isError
                    ? .failed(result.content)
                    : .completed(result.content)

                // Generate a summary asynchronously using the on-device model.
                if !result.isError, let generator = toolCallSummaryGenerator {
                    let toolName = name
                    let arguments = activeToolCalls[index].arguments
                    let resultContent = result.content
                    Task { @MainActor [weak self] in
                        guard let summary = await generator(toolName, arguments, resultContent) else { return }
                        if let idx = self?.activeToolCalls.firstIndex(where: { $0.id == id }) {
                            self?.activeToolCalls[idx].summary = summary
                        }
                    }
                }
            }

        case .finished(let usage, let history):
            streamedInputTokens = usage.inputTokens
            streamedOutputTokens = usage.outputTokens
            streamedReasoningTokens = usage.reasoningTokens
            finishedHistory = history
            // Extract tool call arguments from the finished history.
            // The history contains assistant messages with tool calls that
            // have arguments.
            for message in history where message.role == .assistant {
                for block in message.content {
                    if case .toolCall(let toolCall) = block,
                       let index = activeToolCalls.firstIndex(where: { $0.id == toolCall.id }) {
                        activeToolCalls[index].arguments = toolCall.arguments
                    }
                }
            }
        }
    }

    private func finalizeStream(sessionID: UUID, modelContext: ModelContext) {
        // End the stream session signpost interval.
        if let state = streamIntervalState {
            let totalChars = self.streamingContent.count
            Self.signposter.endInterval("streamSession", state, "\(totalChars) chars total")
            streamIntervalState = nil
        }

        guard !streamingContent.isEmpty || !streamingReasoning.isEmpty || !activeToolCalls.isEmpty else {
            isStreaming = false
            streamingSessionID = nil
            return
        }

        // Find the session
        let descriptor = FetchDescriptor<ChatSession>(
            predicate: #Predicate { $0.id == sessionID }
        )
        guard let session = try? modelContext.fetch(descriptor).first else {
            isStreaming = false
            streamingSessionID = nil
            return
        }

        // Use the finished history to persist all messages from this streaming
        // session. The history contains the full conversation including the
        // original messages; we only need the new ones (everything after the
        // last user message).
        if let history = finishedHistory {
            persistFromHistory(
                history,
                session: session,
                modelContext: modelContext
            )
        } else {
            // Fallback: no history available (e.g. stream was cancelled before
            // finishing). Persist what we have as a single assistant message.
            let toolCallsJSON = Self.encodeCompletedToolCalls(activeToolCalls)
            let contentSegmentsJSON = Self.encodeContentSegments(streamingSegments)
            let record = ChatMessageRecord(
                role: .assistant,
                content: streamingContent,
                reasoning: streamingReasoning.isEmpty ? nil : streamingReasoning,
                inputTokens: streamedInputTokens,
                outputTokens: streamedOutputTokens,
                reasoningTokens: streamedReasoningTokens,
                toolCallsJSON: toolCallsJSON,
                contentSegmentsJSON: contentSegmentsJSON
            )
            record.session = session
            session.messages.append(record)

            // Create tool result records for any completed tool calls so the
            // provider sees matching tool result blocks for every tool call.
            for toolCall in activeToolCalls {
                let resultContent: String
                switch toolCall.state {
                case .completed(let content):
                    resultContent = content
                case .failed(let content):
                    resultContent = content
                case .denied(let reason):
                    resultContent = reason ?? "Denied by user."
                case .running, .pendingApproval:
                    resultContent = "Tool call was interrupted."
                }
                let toolRecord = ChatMessageRecord(
                    role: .tool,
                    content: resultContent,
                    toolCallId: toolCall.id,
                    toolName: toolCall.name
                )
                toolRecord.session = session
                session.messages.append(toolRecord)
            }
        }

        session.updatedAt = Date()
        try? modelContext.save()

        isStreaming = false
        streamingSessionID = nil
    }

    /// Persist new messages from the finished history into the session.
    ///
    /// The history from the agent loop contains the full conversation thread:
    /// `[..., .user, .assistant(toolCalls), .tool, ..., .assistant(final)]`
    ///
    /// We extract only the new messages produced during this streaming session
    /// (everything after the last `.user` message) and create `ChatMessageRecord`
    /// objects for each. This ensures that assistant messages with tool calls
    /// are always followed by corresponding tool result messages, which the
    /// providers require.
    private func persistFromHistory(
        _ history: [Message],
        session: ChatSession,
        modelContext: ModelContext
    ) {
        // Find the index of the last user message — everything after it is new
        guard let lastUserIndex = history.lastIndex(where: { $0.role == .user }) else { return }

        var newMessages = Array(history[(lastUserIndex + 1)...])
        guard !newMessages.isEmpty else { return }

        // Ensure every tool call in the last assistant message has a matching
        // tool result. During cancellation, the history may contain an
        // assistant message with tool calls where some or all tool results
        // are missing (tool execution was interrupted). We append synthetic
        // tool results for any that are missing.
        if let lastMessage = newMessages.last, lastMessage.role == .assistant {
            let toolCalls = Self.toolCalls(in: lastMessage)
            let existingToolResultIds = Set(
                newMessages.flatMap { message -> [String] in
                    message.content.compactMap { block in
                        if case .toolResult(let result) = block { return result.callID }
                        return nil
                    }
                }
            )
            for call in toolCalls where !existingToolResultIds.contains(call.id) {
                newMessages.append(
                    Message(
                        role: .tool,
                        content: [
                            .toolResult(
                                ToolResultBlock(
                                    callID: call.id,
                                    name: call.name,
                                    output: "Tool call was interrupted."
                                )
                            )
                        ]
                    )
                )
            }
        }

        // Build a lookup of active tool calls by id for result/argument data
        let activeToolCallMap = Dictionary(
            uniqueKeysWithValues: activeToolCalls.map { ($0.id, $0) }
        )

        // Track which assistant message index we're on to assign streaming
        // metadata (segments, tokens, reasoning) to the correct one.
        // The final assistant message (the one with no tool calls) gets the
        // accumulated streaming content, reasoning, and token counts.
        // Intermediate assistant messages get their tool calls from the history.
        let lastAssistantIndex = newMessages.lastIndex(where: { $0.role == .assistant })

        for (offset, message) in newMessages.enumerated() {
            let record: ChatMessageRecord
            let isLastAssistant = offset == lastAssistantIndex

            switch message.role {
            case .assistant:
                let toolCalls = Self.toolCalls(in: message)
                let messageText = message.content.compactMap(\.text).joined(separator: "\n")
                let messageReasoning = message.content.compactMap { block -> String? in
                    if case .thinking(let thinking) = block { return thinking.text }
                    return nil
                }.joined(separator: "\n")

                if isLastAssistant {
                    // Final assistant message: use the streamed content, reasoning,
                    // and token usage. Also include tool calls if any (rare for
                    // the final message but possible).
                    let toolCallsForRecord: [ActiveToolCall] = toolCalls.map { call in
                        activeToolCallMap[call.id] ?? ActiveToolCall(
                            id: call.id, name: call.name, arguments: call.arguments,
                            state: .completed("")
                        )
                    }
                    let toolCallsJSON = Self.encodeCompletedToolCalls(toolCallsForRecord)
                    let contentSegmentsJSON = Self.encodeContentSegments(streamingSegments)

                    record = ChatMessageRecord(
                        role: .assistant,
                        content: streamingContent,
                        reasoning: streamingReasoning.isEmpty ? nil : streamingReasoning,
                        inputTokens: streamedInputTokens,
                        outputTokens: streamedOutputTokens,
                        reasoningTokens: streamedReasoningTokens,
                        toolCallsJSON: toolCallsJSON,
                        contentSegmentsJSON: contentSegmentsJSON
                    )
                } else {
                    // Intermediate assistant message: has tool calls but
                    // typically empty or minimal text content.
                    let toolCallsForRecord: [ActiveToolCall] = toolCalls.map { call in
                        activeToolCallMap[call.id] ?? ActiveToolCall(
                            id: call.id, name: call.name, arguments: call.arguments,
                            state: .completed("")
                        )
                    }
                    let toolCallsJSON = Self.encodeCompletedToolCalls(toolCallsForRecord)

                    // Build segments for this intermediate message
                    var intermediateSegments: [StreamingSegment] = []
                    if !messageText.isEmpty {
                        intermediateSegments.append(.text(messageText))
                    }
                    for call in toolCalls {
                        intermediateSegments.append(.toolCall(id: call.id))
                    }
                    let segmentsJSON = Self.encodeContentSegments(intermediateSegments)

                    record = ChatMessageRecord(
                        role: .assistant,
                        content: messageText,
                        reasoning: messageReasoning.isEmpty ? nil : messageReasoning,
                        toolCallsJSON: toolCallsJSON,
                        contentSegmentsJSON: segmentsJSON
                    )
                }

            case .tool:
                guard let result = message.content.compactMap({ block -> ToolResultBlock? in
                    if case .toolResult(let result) = block { return result }
                    return nil
                }).first else { continue }
                record = ChatMessageRecord(
                    role: .tool,
                    content: result.output,
                    toolCallId: result.callID,
                    toolName: result.name
                )

            case .user:
                // Already persisted
                continue
            }

            record.session = session
            session.messages.append(record)
        }
    }

    // MARK: - Context Window Management

    /// Apply `maxMessages` windowing to a message history.
    ///
    /// If `maxMessages` is set on the session, keeps only the most recent
    /// messages. System content is carried separately from the history, so
    /// it is unaffected by windowing. The persisted `ChatMessageRecord`
    /// objects are not affected.
    private func applyMaxMessagesWindow(
        _ history: [Message],
        session: ChatSession
    ) -> [Message] {
        guard let maxMessages = session.maxMessages, maxMessages > 0,
              history.count > maxMessages else {
            return history
        }

        return Array(history.suffix(maxMessages))
    }

    /// Check whether the conversation should be compacted and, if so, perform
    /// compaction by summarizing older messages using the on-device model.
    ///
    /// Returns a (possibly modified) message history where older messages have
    /// been replaced with a summary, with the summary appended to the system
    /// parts. The summary is also persisted as a `ChatMessageRecord` in the
    /// session.
    ///
    /// - Parameters:
    ///   - messages: The full converted message history.
    ///   - systemParts: System prompt parts derived from persisted records.
    ///   - session: The current chat session.
    ///   - contextWindow: The effective context window in tokens, from the
    ///     session override or the model's catalog entry.
    ///   - modelContext: The SwiftData model context for persistence.
    /// - Returns: The system parts and message history, compacted if needed.
    private func compactHistoryIfNeeded(
        _ messages: [Message],
        systemParts: [String],
        session: ChatSession,
        contextWindow: Int?,
        modelContext: ModelContext
    ) async -> (systemParts: [String], messages: [Message]) {
        guard let contextWindowSize = contextWindow, contextWindowSize > 0 else {
            return (systemParts, messages)
        }

        let threshold = session.compactionThreshold ?? 0.7
        let tokenLimit = Int(Double(contextWindowSize) * threshold)

        // Estimate token usage from the history
        let usageByMessageID = Self.tokenUsageByMessageID(session.sortedMessages)
        let estimatedTokens = Self.estimateTokenCount(messages, usageByMessageID: usageByMessageID)
        guard estimatedTokens > tokenLimit else {
            return (systemParts, messages)
        }

        return await performCompaction(
            messages,
            systemParts: systemParts,
            session: session,
            targetTokenBudget: Int(Double(contextWindowSize) * 0.4),
            modelContext: modelContext
        )
    }

    /// Unconditionally compact the conversation history by summarizing older
    /// messages and replacing them with a summary.
    ///
    /// Keeps the most recent messages that fit within `targetTokenBudget` and
    /// summarizes everything before that point. The summary is appended to the
    /// system parts and persisted as a system record.
    private func performCompaction(
        _ messages: [Message],
        systemParts: [String],
        session: ChatSession,
        targetTokenBudget: Int,
        modelContext: ModelContext
    ) async -> (systemParts: [String], messages: [Message]) {
        guard messages.count > 2 else { return (systemParts, messages) }

        let usageByMessageID = Self.tokenUsageByMessageID(session.sortedMessages)

        // Walk backwards from the end to find the split point: keep recent
        // messages that fit within the target budget.
        var recentTokens = 0
        var splitIndex = messages.count
        for i in stride(from: messages.count - 1, through: 0, by: -1) {
            let msgTokens = Self.estimateMessageTokenCount(
                messages[i], usageByMessageID: usageByMessageID
            )
            if recentTokens + msgTokens > targetTokenBudget {
                splitIndex = i + 1
                break
            }
            recentTokens += msgTokens
            if i == 0 { splitIndex = 0 }
        }

        // Ensure we're summarizing at least something
        guard splitIndex > 0 else { return (systemParts, messages) }

        // Ensure the split doesn't break a tool call/result pair.
        // If the message at splitIndex is a tool result, move the split
        // forward to include it and its preceding assistant message.
        var adjustedSplit = splitIndex
        while adjustedSplit < messages.count {
            if messages[adjustedSplit].role == .tool {
                adjustedSplit += 1
            } else {
                break
            }
        }
        splitIndex = adjustedSplit

        let olderMessages = Array(messages[..<splitIndex])
        let recentMessages = Array(messages[splitIndex...])

        guard !olderMessages.isEmpty else { return (systemParts, messages) }

        // Build the transcript for summarization
        let transcript: [(role: String, content: String)] = olderMessages.compactMap { message in
            switch message.role {
            case .user:
                let text = message.content.compactMap(\.text).joined(separator: "\n")
                return (role: "user", content: text.isEmpty ? "[multimodal content]" : text)
            case .assistant:
                let text = message.content.compactMap(\.text).joined(separator: "\n")
                return (role: "assistant", content: text)
            case .tool:
                let result = message.content.compactMap { block -> ToolResultBlock? in
                    if case .toolResult(let result) = block { return result }
                    return nil
                }.first
                guard let result else { return nil }
                let name = result.name ?? "tool"
                return (role: "tool(\(name))", content: String(result.output.prefix(200)))
            }
        }

        // Generate the summary
        let summary: String
        if let generator = conversationSummaryGenerator {
            summary = await generator(transcript)
        } else {
            // Inline fallback if no generator is set
            let userLines = transcript
                .filter { $0.role == "user" }
                .map { "- \(String($0.content.prefix(200)))" }
            summary = "Previous conversation summary:\n" + userLines.joined(separator: "\n")
        }

        // Persist the compaction summary as a system message
        let summaryRecord = ChatMessageRecord(
            role: .system,
            content: summary,
            isCompactionSummary: true,
            compactedMessageCount: olderMessages.count
        )
        summaryRecord.session = session
        session.messages.append(summaryRecord)
        try? modelContext.save()

        return (systemParts + [summary], recentMessages)
    }

    /// Rough token count estimation for a message history.
    ///
    /// Uses persisted token counts from assistant messages where available,
    /// and a character-based heuristic (1 token per 4 characters) for other
    /// message types.
    private static func estimateTokenCount(
        _ history: [Message],
        usageByMessageID: [UUID: Int]
    ) -> Int {
        history.reduce(0) { total, msg in
            total + estimateMessageTokenCount(msg, usageByMessageID: usageByMessageID)
        }
    }

    /// Estimate the token count of a single message.
    private static func estimateMessageTokenCount(
        _ message: Message,
        usageByMessageID: [UUID: Int]
    ) -> Int {
        // Use the persisted token usage when this message corresponds to an
        // assistant record that captured it.
        if let usage = usageByMessageID[message.id] {
            return usage
        }

        var total = 0
        for block in message.content {
            switch block {
            case .text(let text):
                total += max(1, text.count / 4)
            case .image:
                total += 1000  // rough estimate for images
            case .file(let file):
                total += file.isPDF ? 2000 : max(1, (file.textContent?.count ?? 4) / 4)
            case .thinking(let thinking):
                total += max(1, thinking.text.count / 4)
            case .toolCall(let call):
                total += max(1, call.arguments.count / 4)
            case .toolResult(let result):
                total += max(1, result.output.count / 4)
            }
        }
        return max(1, total)
    }

    /// Maps message IDs to the total token usage recorded on their persisted
    /// assistant records, for token estimation during compaction.
    private static func tokenUsageByMessageID(_ records: [ChatMessageRecord]) -> [UUID: Int] {
        var map: [UUID: Int] = [:]
        for record in records where record.role == .assistant {
            if let input = record.inputTokens {
                map[record.id] = input + (record.outputTokens ?? 0)
            }
        }
        return map
    }

    /// The tool calls an assistant message contains.
    private static func toolCalls(in message: Message) -> [ToolCallBlock] {
        message.content.compactMap { block in
            if case .toolCall(let call) = block { return call }
            return nil
        }
    }

    // MARK: - Tool Call Serialization

    public static func encodeCompletedToolCalls(_ toolCalls: [ActiveToolCall]) -> String? {
        let completed = toolCalls.map { call -> CompletedToolCallData in
            switch call.state {
            case .completed(let result):
                return CompletedToolCallData(
                    id: call.id, name: call.name,
                    arguments: call.arguments, result: result, isError: false,
                    summary: call.summary
                )
            case .failed(let error):
                return CompletedToolCallData(
                    id: call.id, name: call.name,
                    arguments: call.arguments, result: error, isError: true
                )
            case .denied(let reason):
                return CompletedToolCallData(
                    id: call.id, name: call.name,
                    arguments: call.arguments, result: reason ?? "Denied by user.", isError: true
                )
            case .running, .pendingApproval:
                return CompletedToolCallData(
                    id: call.id, name: call.name,
                    arguments: call.arguments, result: "Tool call was interrupted.", isError: true
                )
            }
        }
        guard !completed.isEmpty else { return nil }
        guard let data = try? JSONEncoder().encode(completed),
              let json = String(data: data, encoding: .utf8)
        else { return nil }
        return json
    }

    // MARK: - Content Segment Serialization

    public static func encodeContentSegments(_ segments: [StreamingSegment]) -> String? {
        let data = segments.compactMap { segment -> ContentSegmentData? in
            switch segment {
            case .text(let text):
                guard !text.isEmpty else { return nil }
                return ContentSegmentData(type: "text", value: text)
            case .toolCall(let id):
                return ContentSegmentData(type: "toolCall", value: id)
            }
        }
        guard !data.isEmpty else { return nil }
        guard let jsonData = try? JSONEncoder().encode(data),
              let json = String(data: jsonData, encoding: .utf8)
        else { return nil }
        return json
    }
}

/// Protocol for notification service injection from app layer.
public protocol NotificationServiceProtocol: AnyObject {
    func showToolApprovalNotification(toolName: String)
    func clearToolApprovalNotification()
}

// MARK: - Environment Block Builder

/// Builds an OpenCode-style `<env>` block injected into the system prompt to
/// give the model rich context about the session environment.
///
/// Always includes platform and date. When a working directory is provided,
/// also includes the directory path and whether it is a git repository.
private func buildEnvironmentBlock(workingDirectory: String?) -> String {
    let dateFormatter = DateFormatter()
    dateFormatter.dateFormat = "EEE MMM d yyyy"
    let todayString = dateFormatter.string(from: Date())

    #if os(macOS)
    let platform = "macOS"
    #elseif os(iOS)
    let platform = "iOS"
    #else
    let platform = "unknown"
    #endif

    var lines: [String] = []

    if let workDir = workingDirectory {
        lines.append("  Working directory: \(workDir)")

        // Detect whether the directory is inside a git repository
        let isGitRepo: Bool = {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = ["rev-parse", "--is-inside-work-tree"]
            process.currentDirectoryURL = URL(fileURLWithPath: workDir)
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus == 0
            } catch {
                return false
            }
        }()
        lines.append("  Is directory a git repo: \(isGitRepo ? "yes" : "no")")
    }

    lines.append("  Platform: \(platform)")
    lines.append("  Today's date: \(todayString)")

    return "\n\n<env>\n" + lines.joined(separator: "\n") + "\n</env>"
}
