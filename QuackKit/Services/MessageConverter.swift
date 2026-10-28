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

public enum MessageConverter {
    /// Convert persisted SwiftData records to InferenceKit messages for API
    /// calls.
    ///
    /// System records are returned separately as system prompt parts, since
    /// an `InferenceRequest` carries its system layer apart from the message
    /// history. The converted messages keep the record IDs so callers can
    /// correlate history messages back to persisted records.
    public static func toMessages(_ records: [ChatMessageRecord]) -> (systemParts: [String], messages: [Message]) {
        var systemParts: [String] = []
        var messages: [Message] = []

        for record in records {
            switch record.role {
            case .system:
                systemParts.append(record.content)
            case .user:
                var content: [ContentBlock] = []
                if !record.content.isEmpty {
                    content.append(.text(record.content))
                }
                content.append(
                    contentsOf: contentBlocks(attachments: decodeAttachments(from: record.attachmentsJSON))
                )
                messages.append(Message(id: record.id, role: .user, content: content))
            case .assistant:
                var content: [ContentBlock] = []
                if let reasoning = record.reasoning {
                    content.append(.thinking(ThinkingBlock(text: reasoning)))
                }
                if !record.content.isEmpty {
                    content.append(.text(record.content))
                }
                for call in decodeToolCalls(from: record.toolCallsJSON) {
                    content.append(
                        .toolCall(ToolCallBlock(id: call.id, name: call.name, arguments: call.arguments))
                    )
                }
                messages.append(Message(id: record.id, role: .assistant, content: content))
            case .tool:
                guard let toolCallId = record.toolCallId,
                      let toolName = record.toolName
                else { continue }
                messages.append(
                    Message(
                        id: record.id,
                        role: .tool,
                        content: [
                            .toolResult(
                                ToolResultBlock(callID: toolCallId, name: toolName, output: record.content)
                            )
                        ]
                    )
                )
            }
        }

        // Ensure every tool call has a matching tool result and vice versa.
        // This prevents API errors from corrupted persistence (e.g. stream
        // cancellation during tool execution).
        repairToolPairing(&messages)

        return (systemParts, messages)
    }

    /// Adds synthetic tool result messages for orphaned tool calls and
    /// removes orphaned tool result messages that have no matching tool call.
    private static func repairToolPairing(_ messages: inout [Message]) {
        // Collect all tool call ids from assistant messages and all tool
        // result ids from tool messages.
        var toolUseIds = Set<String>()
        var toolResultIds = Set<String>()

        for message in messages {
            for block in message.content {
                switch block {
                case .toolCall(let call):
                    toolUseIds.insert(call.id)
                case .toolResult(let result):
                    toolResultIds.insert(result.callID)
                default:
                    break
                }
            }
        }

        // Remove tool result messages that have no matching tool call
        let orphanedResults = toolResultIds.subtracting(toolUseIds)
        if !orphanedResults.isEmpty {
            messages.removeAll { message in
                message.content.contains { block in
                    if case .toolResult(let result) = block {
                        return orphanedResults.contains(result.callID)
                    }
                    return false
                }
            }
        }

        // Add synthetic tool result messages for tool calls without results.
        // Insert them right after the assistant message that contains the
        // tool call, maintaining correct message ordering.
        let missingResults = toolUseIds.subtracting(toolResultIds)
        if !missingResults.isEmpty {
            var insertions: [(index: Int, message: Message)] = []
            for (i, message) in messages.enumerated() {
                guard message.role == .assistant else { continue }
                for block in message.content {
                    if case .toolCall(let call) = block, missingResults.contains(call.id) {
                        insertions.append((
                            index: i + 1,
                            message: Message(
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
                        ))
                    }
                }
            }
            // Insert in reverse order so indices remain valid
            for insertion in insertions.reversed() {
                messages.insert(insertion.message, at: min(insertion.index, messages.count))
            }
        }
    }

    // MARK: - Tool Call Serialization

    private struct ToolCallData: Codable {
        let id: String
        let name: String
        let arguments: String?

        // Also decode optional fields from CompletedToolCallData format
        // so the same struct can parse both serialization formats.
        let result: String?
        let isError: Bool?

        init(id: String, name: String, arguments: String) {
            self.id = id
            self.name = name
            self.arguments = arguments
            self.result = nil
            self.isError = nil
        }
    }

    static func decodeToolCalls(from json: String?) -> [ToolCall] {
        guard let json, !json.isEmpty,
              let data = json.data(using: .utf8),
              let calls = try? JSONDecoder().decode([ToolCallData].self, from: data)
        else { return [] }
        return calls.map { ToolCall(id: $0.id, name: $0.name, arguments: $0.arguments ?? "{}") }
    }

    static func encodeToolCalls(_ toolCalls: [ToolCall]) -> String? {
        guard !toolCalls.isEmpty else { return nil }
        let data = toolCalls.map { ToolCallData(id: $0.id, name: $0.name, arguments: $0.arguments) }
        guard let jsonData = try? JSONEncoder().encode(data),
              let json = String(data: jsonData, encoding: .utf8)
        else { return nil }
        return json
    }

    // MARK: - Content Blocks

    /// Build message content blocks from attachments. Text attachments are
    /// inlined as text blocks; images and PDFs become their block types.
    public static func contentBlocks(attachments: [Attachment]) -> [ContentBlock] {
        attachments.compactMap { attachment in
            switch attachment.type {
            case .image:
                return ContentBlock.image(ImageBlock(data: attachment.data, mediaType: attachment.mimeType))
            case .pdf:
                return ContentBlock.file(FileBlock(
                    data: attachment.data,
                    filename: attachment.fileName ?? "attachment.pdf",
                    mediaType: "application/pdf"
                ))
            case .text, .markdown:
                guard let text = String(data: attachment.data, encoding: .utf8) else { return nil }
                return ContentBlock.text(text)
            }
        }
    }
}
