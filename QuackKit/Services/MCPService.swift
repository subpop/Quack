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
import JSONRPCKit
import MCPKit
import QuackInterface

/// Bridges an MCPKit tool so it can be used in a `QuackToolContext` tool
/// chain. MCP tools never read the context — they always call out to an
/// external server process — so the bridge discards the `QuackToolContext`
/// and talks to the server through its `Client`.
struct MCPToolBridge: AnyTool, Sendable {
    typealias Context = QuackToolContext

    let client: Client
    let tool: Tool
    let callTimeout: TimeInterval

    var name: String { tool.name }
    var description: String { tool.description ?? "" }

    var parametersSchema: JSONSchema {
        .raw(Self.schemaValue(tool.inputSchema))
    }

    func execute(arguments: Data, context: QuackToolContext) async throws -> ToolResult {
        let argumentsObject: [String: JSONRPCKit.JSONValue]
        if let text = String(data: arguments, encoding: .utf8),
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            argumentsObject = try JSONDecoder().decode(
                [String: JSONRPCKit.JSONValue].self, from: arguments
            )
        } else {
            argumentsObject = [:]
        }

        let result = try await client.callTool(
            name: tool.name,
            arguments: argumentsObject,
            timeout: callTimeout
        )
        return ToolResult(content: result.combinedText, isError: result.isError)
    }

    /// Converts a JSONRPCKit JSON value to an InferenceKit JSON value via a
    /// Codable round-trip, for the `.raw` schema case.
    private static func schemaValue(_ value: JSONRPCKit.JSONValue) -> InferenceKit.JSONValue {
        guard let data = try? JSONEncoder().encode(value),
              let parsed = try? InferenceKit.JSONValue(parsing: data)
        else { return .object([:]) }
        return parsed
    }
}

@Observable
@MainActor
public final class MCPService: MCPServiceProtocol {

    // MARK: - Observable State

    /// Per-server connection status: server config ID -> state.
    public private(set) var serverStates: [UUID: MCPServerState] = [:]

    /// Tools discovered from each connected server, keyed by server config ID.
    /// Stored as bridged tools so they conform to `AnyTool<QuackToolContext>`.
    public private(set) var toolsByServer: [UUID: [any AnyTool<QuackToolContext>]] = [:]

    // MARK: - Private State

    /// One long-lived task per server, keyed by config ID.
    private var serverTasks: [UUID: Task<Void, Never>] = [:]

    // MARK: - Init

    public init() {}

    // MARK: - Derived Properties

    /// All tools across all connected servers.
    public var availableTools: [any AnyTool<QuackToolContext>] {
        toolsByServer.values.flatMap { $0 }
    }

    /// Whether any server is currently connecting.
    public var isConnecting: Bool {
        serverStates.values.contains(.connecting)
    }

    /// Whether at least one server is connected with tools.
    public var isConnected: Bool {
        serverStates.values.contains(.connected) && !toolsByServer.isEmpty
    }

    // MARK: - Server Lifecycle

    /// Synchronize running server connections to match the desired set of server IDs.
    ///
    /// Call this whenever the set of servers that should be running changes.
    /// It will start servers that aren't running and stop servers that should no longer run.
    public func syncServers(desired: Set<UUID>, allConfigs: [MCPServerConfig]) {
        let running = Set(serverTasks.keys)

        // Stop servers that are no longer desired
        for id in running.subtracting(desired) {
            stopServer(id: id)
        }

        // Start servers that are desired but not running
        for id in desired.subtracting(running) {
            if let config = allConfigs.first(where: { $0.id == id }) {
                startServer(config: config)
            }
        }
    }

    /// Start a single MCP server connection.
    public func startServer(config: MCPServerConfig) {
        // Don't start if already running
        guard serverTasks[config.id] == nil else { return }

        serverStates[config.id] = .connecting

        let serverID = config.id
        let command = config.command.trimmingCharacters(in: .whitespacesAndNewlines)
        let arguments = config.arguments
        let environment = config.environmentVariables.isEmpty ? nil : config.environmentVariables
        let workingDirectory = config.workingDirectory
        let initializationTimeout = config.initializationTimeout
        let toolCallTimeout = config.toolCallTimeout

        serverTasks[serverID] = Task { [weak self] in
            do {
                let client = try Client(
                    command: command,
                    args: arguments,
                    environment: environment,
                    currentDirectory: workingDirectory
                )
                do {
                    try await client.connect(timeout: initializationTimeout)
                    let tools = try await client.listTools(timeout: initializationTimeout)

                    let bridged = tools.map { tool in
                        MCPToolBridge(client: client, tool: tool, callTimeout: toolCallTimeout)
                            as any AnyTool<QuackToolContext>
                    }
                    await MainActor.run {
                        self?.toolsByServer[serverID] = bridged
                        self?.serverStates[serverID] = .connected
                    }

                    // Keep the connection alive until cancelled
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(1))
                    }
                } catch {
                    await client.close()
                    throw error
                }
            } catch is CancellationError {
                // Normal shutdown, don't report as error
            } catch {
                await MainActor.run {
                    self?.serverStates[serverID] = .error(error.localizedDescription)
                }
            }

            // Clean up on exit
            await MainActor.run {
                self?.toolsByServer.removeValue(forKey: serverID)
                if self?.serverStates[serverID] == .connected || self?.serverStates[serverID] == .connecting {
                    self?.serverStates[serverID] = .disconnected
                }
            }
        }
    }

    /// Stop a single MCP server connection.
    public func stopServer(id: UUID) {
        serverTasks[id]?.cancel()
        serverTasks.removeValue(forKey: id)
        toolsByServer.removeValue(forKey: id)
        serverStates[id] = .disconnected
    }

    /// Disconnect all MCP servers.
    public func disconnectAll() {
        for (id, task) in serverTasks {
            task.cancel()
            serverStates[id] = .disconnected
        }
        serverTasks.removeAll()
        toolsByServer.removeAll()
    }

    // MARK: - Per-Session Tool Filtering

    /// Get tools for a specific chat session, filtered by the session's enabled
    /// MCP servers. Returns the tools along with the set of tool names that
    /// require user approval (effective permission `.ask`).
    /// Tools with `.deny` permission are excluded from the returned array.
    public func tools(
        for session: ChatSession,
        allConfigs: [MCPServerConfig]
    ) -> (tools: [any AnyTool<QuackToolContext>], askToolNames: Set<String>) {
        guard let enabledIDs = session.enabledMCPServerIDs else {
            return ([], [])
        }

        var resultTools: [any AnyTool<QuackToolContext>] = []
        var askNames: Set<String> = []

        for serverID in enabledIDs {
            let serverTools = toolsByServer[serverID] ?? []
            let serverDefault = allConfigs.first(where: { $0.id == serverID })?.toolPermission ?? .ask

            for tool in serverTools {
                let effectivePermission = session.effectivePermission(
                    for: tool.name,
                    serverDefault: serverDefault
                )

                // Exclude denied tools entirely
                if effectivePermission == .deny { continue }

                resultTools.append(tool)
                if effectivePermission == .ask {
                    askNames.insert(tool.name)
                }
            }
        }

        return (resultTools, askNames)
    }

    /// Returns tools for a set of server IDs (without permission wrapping, for internal use).
    public func tools(forServerIDs ids: Set<UUID>) -> [any AnyTool<QuackToolContext>] {
        ids.flatMap { id in
            toolsByServer[id] ?? []
        }
    }

    // MARK: - Query Helpers

    /// The state of a specific server, or `.disconnected` if unknown.
    public func state(for serverID: UUID) -> MCPServerState {
        serverStates[serverID] ?? .disconnected
    }

    /// The number of tools discovered from a specific server.
    public func toolCount(for serverID: UUID) -> Int {
        toolsByServer[serverID]?.count ?? 0
    }

    /// Summary info for each tool from a specific server.
    public func toolSummaries(for serverID: UUID) -> [MCPToolSummary] {
        (toolsByServer[serverID] ?? []).map { tool in
            MCPToolSummary(name: tool.name, description: tool.description)
        }
    }
}
