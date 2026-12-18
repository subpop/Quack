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

import SwiftUI
import SwiftData
import AppKit

struct ChatView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.providerService) private var providerService
    @Environment(\.chatService) private var chatService
    @Environment(\.mcpService) private var mcpService
    @Environment(\.builtInToolService) private var builtInToolService
    @Environment(\.mlxModelServiceBox) private var mlxModelService

    @Query(sort: \ProviderProfile.sortOrder) private var profiles: [ProviderProfile]
    @Query private var mcpServerConfigs: [MCPServerConfig]

    let session: ChatSession

    @State private var isDropTargeted = false
    @State private var droppedURLs: [URL] = []
    @State private var isCompacting = false

    private var isStreamingThisSession: Bool {
        chatService.isStreaming && chatService.streamingSessionID == session.id
    }

    var body: some View {
        messageList
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 0) {
                    if isStreamingThisSession {
                        ResponseIndicatorView()
                            .padding(.vertical, 6)
                    }
                    TokenStatsBar(session: session)
                    ComposerView(
                        isDropTargeted: $isDropTargeted,
                        droppedURLs: $droppedURLs,
                        isStreaming: isStreamingThisSession,
                        onSend: { text, attachments in sendMessage(text, attachments: attachments) },
                        onStop: { chatService.stopStreaming() }
                    )
                }
            }
            .overlay {
                if isDropTargeted {
                    dropOverlay
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                droppedURLs = urls
                return !urls.isEmpty
            } isTargeted: { targeted in
                withAnimation(.easeInOut(duration: 0.15)) {
                    isDropTargeted = targeted
                }
            }
            .navigationTitle(session.title)
            .navigationSubtitle(modelSubtitle)
            .onReceive(NotificationCenter.default.publisher(for: .copyLastResponse)) { _ in
                copyLastResponse()
            }
            .onReceive(NotificationCenter.default.publisher(for: .regenerateLastResponse)) { _ in
                regenerateLastResponse()
            }
            .onReceive(NotificationCenter.default.publisher(for: .compactConversation)) { _ in
                compactConversation()
            }
    }

    // MARK: - Message List

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                let displayedMessages = session.sortedMessages.filter { $0.role != .tool }

                LazyVStack(spacing: 2) {
                    // Date header for first message
                    if let first = displayedMessages.first {
                        dateHeader(for: first.timestamp)
                    }

                    // Tool results are displayed inline within ToolCallView.
                    ForEach(displayedMessages.enumerated(), id: \.element.id) { index, message in
                        if index > 0,
                           message.timestamp.timeIntervalSince(displayedMessages[index - 1].timestamp) >= 15 * 60 {
                            Text(message.timestamp, format: .dateTime.month(.abbreviated).day().hour().minute())
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                        }

                        MessageBubble(message: message)
                            .id(message.id)
                    }

                    // Streaming content (includes inline tool approval UI)
                    if isStreamingThisSession {
                        streamingBubble
                    }

                    // Error display
                    if let error = chatService.streamingError,
                       chatService.errorSessionID == session.id {
                        errorView(error)
                            .padding(.horizontal, 16)
                            .id("error")
                    }
                }
                .padding(.vertical, 12)
            }
            .scrollContentBackground(.hidden)
            .onChange(of: session.messages.count) {
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: chatService.streamingContent) {
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: chatService.streamingError) {
                if chatService.streamingError != nil {
                    scrollToBottom(proxy: proxy)
                }
            }
            .onChange(of: chatService.pendingApprovalToolCallID) {
                if chatService.pendingApprovalToolCallID != nil {
                    scrollToBottom(proxy: proxy)
                }
            }
        }
    }

    private func dateHeader(for date: Date) -> some View {
        Text(date, format: .dateTime.month(.wide).day().year())
            .font(.caption.weight(.medium))
            .foregroundStyle(.tertiary)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
    }

    // MARK: - Streaming Content

    @ViewBuilder
    private var streamingBubble: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Reasoning (before interleaved content)
            if !chatService.streamingReasoning.isEmpty {
                ReasoningView(reasoning: chatService.streamingReasoning, isStreaming: true)
                    .padding(.horizontal, 16)
            }

            // Interleaved segments: text and tool calls in order
            let segments = chatService.streamingSegments
            if segments.isEmpty && isStreamingThisSession && showsMLXLoadingPlaceholder {
                // No segments yet and MLX is preparing — show loading placeholder
                mlxAwareLoadingPlaceholder
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        Color(.controlBackgroundColor),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .padding(.horizontal, 16)
            } else if !segments.isEmpty {
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    switch segment {
                    case .text(let text):
                        if !text.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                MarkdownContentView(blocks: MarkdownRenderer.renderBlocks(text), isStreaming: true)
                            }
                            .padding(.trailing, 60)
                            .padding(.horizontal, 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    case .toolCall(let id):
                        if let toolCall = chatService.activeToolCalls.first(where: { $0.id == id }) {
                            ToolCallView(
                                toolCall: ToolCallDisplayData(from: toolCall),
                                onApprove: { chatService.approveToolCall(id: $0) },
                                onDeny: { chatService.denyToolCall(id: $0) }
                            )
                            .padding(.horizontal, 16)
                        }
                    }
                }
            }
        }
        .id("streaming")
    }

    // MARK: - MLX Loading Placeholder

    /// Whether the MLX loading placeholder has content worth showing
    /// (downloading or loading states). False for non-MLX providers
    /// and when the MLX model is already ready.
    private var showsMLXLoadingPlaceholder: Bool {
        let resolvedProfile = providerService.resolvedProfile(for: session, profiles: profiles)
        guard resolvedProfile?.platform == .mlx else { return false }
        switch mlxModelService.loadState {
        case .downloading, .loading:
            return true
        default:
            return false
        }
    }

    /// Shows an MLX-specific loading indicator (download progress or loading spinner)
    /// when the resolved provider is MLX and the model is being prepared.
    /// Empty for non-MLX providers since the response indicator is shown
    /// above the composer instead.
    @ViewBuilder
    private var mlxAwareLoadingPlaceholder: some View {
        let resolvedProfile = providerService.resolvedProfile(for: session, profiles: profiles)
        let isMLX = resolvedProfile?.platform == .mlx

        if isMLX {
            switch mlxModelService.loadState {
            case .downloading(let progress):
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.down.circle")
                            .foregroundStyle(.secondary)
                        Text("Downloading model\u{2026}")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress)
                        .frame(maxWidth: 200)
                    Text("\(Int(progress * 100))% complete")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

            case .loading:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Loading model into memory\u{2026}")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

            default:
                EmptyView()
            }
        }
    }

    private func errorView(_ error: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .imageScale(.small)
            Text(error)
                .foregroundStyle(.secondary)
                .font(.subheadline)
                .textSelection(.enabled)
            Spacer()
            Button {
                chatService.dismissError()
            } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(.secondary)
                    .imageScale(.small)
            }
            .buttonStyle(.plain)
            .help("Dismiss error")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }


    private var dropOverlay: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)

            VStack(spacing: 12) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("Drop images or PDFs to attach")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .transition(.opacity)
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.2)) {
            if chatService.streamingError != nil, chatService.errorSessionID == session.id {
                proxy.scrollTo("error", anchor: .bottom)
            } else if isStreamingThisSession {
                proxy.scrollTo("streaming", anchor: .bottom)
            } else if let last = session.sortedMessages.last {
                proxy.scrollTo(last.id, anchor: .bottom)
            }
        }
    }

    // MARK: - Conversation Compaction

    private var canCompactConversation: Bool {
        !isStreamingThisSession && !isCompacting && session.messages.count >= 3
    }

    private var latestAssistantResponse: ChatMessageRecord? {
        session.sortedMessages.last { $0.role == .assistant && !$0.content.isEmpty }
    }

    private var latestUserMessage: ChatMessageRecord? {
        session.sortedMessages.last { $0.role == .user }
    }

    private func copyLastResponse() {
        guard let response = latestAssistantResponse else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(response.content, forType: .string)
    }

    private func regenerateLastResponse() {
        guard !isStreamingThisSession, let message = latestUserMessage else { return }
        resubmitMessage(message)
    }

    private func compactConversation() {
        guard canCompactConversation else { return }
        isCompacting = true
        Task {
            await chatService.compactConversation(
                in: session,
                modelContext: modelContext,
                providerService: providerService,
                profiles: profiles
            )
            isCompacting = false
        }
    }

    // MARK: - Actions

    private func sendMessage(_ text: String, attachments: [Attachment]) {
        let (tools, approvalPolicy) = allToolsForSession()

        chatService.sendMessage(
            text,
            attachments: attachments,
            in: session,
            modelContext: modelContext,
            providerService: providerService,
            profiles: profiles,
            tools: tools,
            approvalPolicy: approvalPolicy
        )
    }

    private func resubmitMessage(_ message: ChatMessageRecord) {
        let (tools, approvalPolicy) = allToolsForSession()

        chatService.resubmitMessage(
            message,
            in: session,
            modelContext: modelContext,
            providerService: providerService,
            profiles: profiles,
            tools: tools,
            approvalPolicy: approvalPolicy
        )
    }

    /// Combines built-in tools and MCP server tools for the current session.
    /// Returns the tools along with a `ToolApprovalPolicy` that identifies
    /// which tools require user approval before execution.
    private func allToolsForSession() -> (tools: [any AnyTool<QuackToolContext>], approvalPolicy: ToolApprovalPolicy) {
        let builtIn = builtInToolService.tools(for: session)
        let mcp = mcpService.tools(for: session, allConfigs: mcpServerConfigs)

        let allTools = builtIn.tools + mcp.tools
        let allAskNames = builtIn.askToolNames.union(mcp.askToolNames)

        let policy: ToolApprovalPolicy = allAskNames.isEmpty ? .none : .tools(allAskNames)
        return (allTools, policy)
    }

    private var modelSubtitle: String {
        let profile = providerService.resolvedProfile(for: session, profiles: profiles)
        let model = providerService.resolvedModel(for: session, profiles: profiles)
        return "\(profile?.name ?? "No Provider") \u{00B7} \(model)"
    }
}

#Preview {
    let container = PreviewSupport.container
    let data = PreviewSupport.seed(container)

    NavigationSplitView {
        Text("Sidebar")
    } detail: {
        ChatView(session: data.session)
    }
    .previewEnvironment(container: container)
    .frame(width: 700, height: 500)
}
