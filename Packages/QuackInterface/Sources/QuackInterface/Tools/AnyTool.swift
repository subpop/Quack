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

/// A type-erased tool that an agent can call.
public protocol AnyTool<Context>: Sendable {
    associatedtype Context: ToolContext

    var name: String { get }
    var description: String { get }
    var parametersSchema: JSONSchema { get }

    /// Whether this tool can safely execute concurrently with other tools.
    var isConcurrencySafe: Bool { get }

    /// Whether this tool only reads state without producing side effects.
    var isReadOnly: Bool { get }

    /// Per-tool override for the maximum tool result length before truncation, or `nil` to use the global default.
    var maxResultCharacters: Int? { get }

    /// Per-tool override for execution timeout, or `nil` to use the agent or chat default.
    var toolTimeout: Duration? { get }

    /// Whether to request provider-side strict schema enforcement on this tool's arguments.
    var strict: Bool? { get }

    func execute(arguments: Data, context: Context) async throws -> ToolResult
}

public extension AnyTool {
    var isConcurrencySafe: Bool {
        false
    }

    var isReadOnly: Bool {
        false
    }

    var maxResultCharacters: Int? {
        nil
    }

    var toolTimeout: Duration? {
        nil
    }

    var strict: Bool? {
        nil
    }
}
