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

@MainActor
struct MessageConverterTests {
    @Test func convertUserMessage() {
        let record = ChatMessageRecord(role: .user, content: "Hello")
        let (systemParts, messages) = MessageConverter.toMessages([record])
        #expect(systemParts.isEmpty)
        #expect(messages.count == 1)
        #expect(messages[0].role == .user)
        guard case .text(let text)? = messages[0].content.first else {
            Issue.record("Expected a text block")
            return
        }
        #expect(text == "Hello")
    }

    @Test func convertSystemMessage() {
        let record = ChatMessageRecord(role: .system, content: "You are helpful")
        let (systemParts, messages) = MessageConverter.toMessages([record])
        #expect(systemParts == ["You are helpful"])
        #expect(messages.isEmpty)
    }

    @Test func convertAssistantMessage() {
        let record = ChatMessageRecord(role: .assistant, content: "Hi there!")
        let (_, messages) = MessageConverter.toMessages([record])
        #expect(messages.count == 1)
        #expect(messages[0].role == .assistant)
        #expect(messages[0].content.compactMap(\.text) == ["Hi there!"])
    }

    @Test func convertToolMessage() {
        // Tool message must be paired with a preceding assistant message containing the tool call
        // to survive repair. Create a proper pair.
        let toolCallsJSON = """
        [{"id":"tc_1","name":"readFile","arguments":"{}"}]
        """
        let assistantRecord = ChatMessageRecord(
            role: .assistant,
            content: "",
            toolCallsJSON: toolCallsJSON
        )
        let toolRecord = ChatMessageRecord(
            role: .tool,
            content: "file contents",
            toolCallId: "tc_1",
            toolName: "readFile"
        )
        let (_, messages) = MessageConverter.toMessages([assistantRecord, toolRecord])
        // Should have assistant + tool
        #expect(messages.count == 2)
        #expect(messages[1].role == .tool)
        guard case .toolResult(let result)? = messages[1].content.first else {
            Issue.record("Expected a tool result block")
            return
        }
        #expect(result.callID == "tc_1")
        #expect(result.name == "readFile")
        #expect(result.output == "file contents")
    }

    @Test func toolMessageWithoutIdIsSkipped() {
        let record = ChatMessageRecord(role: .tool, content: "orphan")
        let (_, messages) = MessageConverter.toMessages([record])
        #expect(messages.isEmpty)
    }

    @Test func convertAssistantWithToolCalls() {
        let toolCallsJSON = """
        [{"id":"tc_1","name":"readFile","arguments":"{\\"path\\":\\"/tmp/test\\"}"}]
        """
        let assistantRecord = ChatMessageRecord(
            role: .assistant,
            content: "Let me read that file.",
            toolCallsJSON: toolCallsJSON
        )
        // Add a matching tool result to prevent repair from adding a synthetic one
        let toolRecord = ChatMessageRecord(
            role: .tool,
            content: "file contents here",
            toolCallId: "tc_1",
            toolName: "readFile"
        )
        let (_, messages) = MessageConverter.toMessages([assistantRecord, toolRecord])
        // Should have assistant + tool (both preserved since they're paired)
        #expect(messages.count == 2)
        let toolCalls = messages[0].content.compactMap { block -> ToolCallBlock? in
            if case .toolCall(let call) = block { return call }
            return nil
        }
        #expect(toolCalls.count == 1)
        #expect(toolCalls[0].id == "tc_1")
        #expect(toolCalls[0].name == "readFile")
        #expect(toolCalls[0].arguments.contains("/tmp/test"))
    }

    @Test func convertAssistantWithReasoning() {
        let record = ChatMessageRecord(
            role: .assistant,
            content: "The answer is 42.",
            reasoning: "I need to think about this..."
        )
        let (_, messages) = MessageConverter.toMessages([record])
        guard case .thinking(let thinking)? = messages[0].content.first else {
            Issue.record("Expected a thinking block first")
            return
        }
        #expect(thinking.text == "I need to think about this...")
    }

    @Test func repairOrphanedToolResults() {
        let assistantRecord = ChatMessageRecord(role: .assistant, content: "Hi")
        let orphanToolRecord = ChatMessageRecord(
            role: .tool, content: "orphan result",
            toolCallId: "nonexistent_tc", toolName: "someTool"
        )
        let (_, messages) = MessageConverter.toMessages([assistantRecord, orphanToolRecord])
        #expect(messages.count == 1)
        #expect(messages[0].role == .assistant)
    }

    @Test func repairMissingToolResults() {
        let toolCallsJSON = """
        [{"id":"tc_1","name":"readFile","arguments":"{}"}]
        """
        let assistantRecord = ChatMessageRecord(
            role: .assistant,
            content: "Reading file...",
            toolCallsJSON: toolCallsJSON
        )
        let (_, messages) = MessageConverter.toMessages([assistantRecord])
        #expect(messages.count == 2)
        guard case .toolResult(let result)? = messages[1].content.first else {
            Issue.record("Expected synthetic tool result")
            return
        }
        #expect(result.callID == "tc_1")
        #expect(result.name == "readFile")
        #expect(result.output == "Tool call was interrupted.")
    }

    @Test func recordIDPreservedOnMessages() {
        let record = ChatMessageRecord(role: .user, content: "Hello")
        let (_, messages) = MessageConverter.toMessages([record])
        #expect(messages[0].id == record.id)
    }

    @Test func userMessageAttachmentsFollowText() {
        let attachment = Attachment(
            type: .text,
            mimeType: "text/plain",
            data: Data("attached".utf8),
            fileName: "notes.txt"
        )
        let record = ChatMessageRecord(
            role: .user,
            content: "See attached.",
            attachmentsJSON: encodeAttachments([attachment])
        )
        let (_, messages) = MessageConverter.toMessages([record])
        #expect(messages[0].content.count == 2)
        guard case .text("See attached.") = messages[0].content[0] else {
            Issue.record("Expected the message text block first")
            return
        }
        guard case .text(let attached) = messages[0].content[1] else {
            Issue.record("Expected the inline text attachment second")
            return
        }
        #expect(attached == "attached")
    }

    @Test func multipleMessagesConversion() {
        let records = [
            ChatMessageRecord(role: .system, content: "System prompt"),
            ChatMessageRecord(role: .user, content: "What is 2+2?"),
            ChatMessageRecord(role: .assistant, content: "4"),
        ]
        let (systemParts, messages) = MessageConverter.toMessages(records)
        #expect(systemParts == ["System prompt"])
        #expect(messages.count == 2)
        #expect(messages.map(\.role) == [.user, .assistant])
    }
}
