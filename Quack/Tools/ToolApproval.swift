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

/// Determines which tools require human approval before execution.
public enum ToolApprovalPolicy: Sendable, Equatable {
    case none
    case allTools
    case tools(Set<String>)
}

extension ToolApprovalPolicy {
    public func requiresApproval(toolName: String, allowlist: Set<String>) -> Bool {
        if allowlist.contains(toolName) { return false }
        switch self {
        case .none: return false
        case .allTools: return true
        case let .tools(names): return names.contains(toolName)
        }
    }
}

/// Describes a pending tool call that requires approval before execution.
public struct ToolApprovalRequest: Sendable, Equatable, Codable {
    public let toolCallId: String
    public let toolName: String
    public let arguments: String
    public let toolDescription: String

    public init(toolCallId: String, toolName: String, arguments: String, toolDescription: String) {
        self.toolCallId = toolCallId
        self.toolName = toolName
        self.arguments = arguments
        self.toolDescription = toolDescription
    }
}

/// Captures the caller's decision for a pending tool approval request.
public enum ToolApprovalDecision: Sendable, Equatable {
    case approve
    case deny(reason: String? = nil)
}

/// Receives approval requests and returns the user's decision. The handler
/// may suspend (for example while waiting for the user to respond in the UI).
public typealias ToolApprovalHandler = @Sendable (ToolApprovalRequest) async -> ToolApprovalDecision
