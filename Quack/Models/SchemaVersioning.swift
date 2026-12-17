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
import SwiftData

// MARK: - Schema V1 (Baseline)

/// Captures the current schema as the V1 baseline.
///
/// Each nested `@Model` class is a snapshot of the persisted stored properties
/// at this version. When the schema evolves, add a new `QuackSchemaV2` with
/// updated model definitions and a corresponding migration stage.
public enum QuackSchemaV1: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?

        public var enabledMCPServerIDsRaw: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }
}

// MARK: - Schema V2 (Content Segments + Max Tool Rounds)

/// Adds `contentSegmentsJSON` to `ChatMessageRecord` for interleaved
/// tool call / text rendering, `maxToolRounds` to `ChatSession` and
/// `Assistant` for configurable tool-calling iteration limits, and
/// `toolPermissionDefaultsJSON` to `Assistant` for per-tool permission defaults.
public enum QuackSchemaV2: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(2, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }
}

// MARK: - Schema V3 (Built-in Tools)

/// Adds `enabledBuiltInToolIDsRaw` to `ChatSession` and `Assistant` for
/// per-session and per-assistant built-in tool enable/disable configuration.
public enum QuackSchemaV3: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(3, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }
}

// MARK: - Schema V4

/// V4 adds `modelsDevProviderID` to `ProviderProfile` for per-provider pricing lookups.
public enum QuackSchemaV4: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(4, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }
}

// MARK: - Schema V5 (Agent Skills & Working Directory)

/// V5 introduces the `AgentSkill` model for installed skills, adds
/// `alwaysEnabledSkillNamesRaw` to `ChatSession` and `Assistant`,
/// and `workingDirectory` to `ChatSession`.
public enum QuackSchemaV5: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(5, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V6 (Session Summary)

/// V6 adds `summary` to `ChatSession` for auto-generated session topic summaries.
public enum QuackSchemaV6: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(6, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V7 (Attachments)

public enum QuackSchemaV7: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(7, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var attachmentsJSON: String?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V8 (Context Window Management)

/// V8 adds `isCompactionSummary` and `compactedMessageCount` to
/// `ChatMessageRecord` for context compaction.
public enum QuackSchemaV8: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(8, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?

        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var projectID: String?
        public var location: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }

}

// MARK: - Schema V10 (Wire Protocol Provider Reset)

/// V10 drops the Vertex AI columns from `ProviderProfile` and carries a data
/// migration that deletes all stored provider profiles. Their stored
/// `kindRaw` values name the old platforms, which no longer map onto the
/// wire-protocol `ProviderPlatform` cases.
public enum QuackSchemaV10: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(10, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V11 (Custom Provider Headers)

/// V11 adds `customHeadersJSON` to `ProviderProfile`.
public enum QuackSchemaV11: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(11, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var requiresAPIKey: Bool
        public var customHeadersJSON: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID = UUID(), name: String = "", kindRaw: String = "", isEnabled: Bool = true, sortOrder: Int = 0, iconName: String = "", iconIsCustom: Bool = false, iconColorName: String = "", requiresAPIKey: Bool = true, defaultModel: String = "", maxTokens: Int = 4096, cachingEnabled: Bool = false, retryMaxAttempts: Int = 3, retryBaseDelay: Double = 1.0, retryMaxDelay: Double = 30.0) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.requiresAPIKey = requiresAPIKey
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V12 (Derived API Key Requirement)

/// V12 drops the stored `requiresAPIKey` column from `ProviderProfile`; the
/// flag is now derived from the provider's wire protocol.
public enum QuackSchemaV12: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(12, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var customHeadersJSON: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID, name: String, kindRaw: String, isEnabled: Bool, sortOrder: Int, iconName: String, iconIsCustom: Bool, iconColorName: String, baseURL: String?, customHeadersJSON: String?, defaultModel: String, maxTokens: Int, contextWindowSize: Int?, reasoningEffort: String?, cachingEnabled: Bool, retryMaxAttempts: Int, retryBaseDelay: Double, retryMaxDelay: Double, modelsDevProviderID: String?) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.baseURL = baseURL
            self.customHeadersJSON = customHeadersJSON
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.contextWindowSize = contextWindowSize
            self.reasoningEffort = reasoningEffort
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
            self.modelsDevProviderID = modelsDevProviderID
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V13 (Session Context Override)

/// V13 adds `contextWindowTokens` to `ChatSession`, a per-session override
/// for the context window that otherwise comes from the model catalog.
public enum QuackSchemaV13: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(13, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var contextWindowTokens: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var customHeadersJSON: String?

        public var defaultModel: String

        public var maxTokens: Int
        public var contextWindowSize: Int?
        public var reasoningEffort: String?

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID, name: String, kindRaw: String, isEnabled: Bool, sortOrder: Int, iconName: String, iconIsCustom: Bool, iconColorName: String, baseURL: String?, customHeadersJSON: String?, defaultModel: String, maxTokens: Int, contextWindowSize: Int?, reasoningEffort: String?, cachingEnabled: Bool, retryMaxAttempts: Int, retryBaseDelay: Double, retryMaxDelay: Double, modelsDevProviderID: String?) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.baseURL = baseURL
            self.customHeadersJSON = customHeadersJSON
            self.defaultModel = defaultModel
            self.maxTokens = maxTokens
            self.contextWindowSize = contextWindowSize
            self.reasoningEffort = reasoningEffort
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
            self.modelsDevProviderID = modelsDevProviderID
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V14 (Model Options Off The Profile)

/// V14 drops the `maxTokens`, `contextWindowSize`, and `reasoningEffort`
/// columns from `ProviderProfile`; model options now live on the persona
/// and session, and context windows come from the model catalog.
public enum QuackSchemaV14: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(14, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var contextWindowTokens: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?

        public var assistantIDString: String?

        public var summary: String?

        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date

        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?

        public var reasoning: String?

        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?

        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?

        public var toolCallId: String?
        public var toolName: String?

        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int

        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String

        public var baseURL: String?
        public var customHeadersJSON: String?

        public var defaultModel: String

        public var cachingEnabled: Bool

        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double

        public var modelsDevProviderID: String?

        public init(id: UUID, name: String, kindRaw: String, isEnabled: Bool, sortOrder: Int, iconName: String, iconIsCustom: Bool, iconColorName: String, baseURL: String?, customHeadersJSON: String?, defaultModel: String, cachingEnabled: Bool, retryMaxAttempts: Int, retryBaseDelay: Double, retryMaxDelay: Double, modelsDevProviderID: String?) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.baseURL = baseURL
            self.customHeadersJSON = customHeadersJSON
            self.defaultModel = defaultModel
            self.cachingEnabled = cachingEnabled
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
            self.modelsDevProviderID = modelsDevProviderID
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double

        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?

        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V15 (Connection-Only Provider Profiles)

/// V15 removes model selection and prompt caching preferences from provider
/// profiles. Saved model defaults are copied to linked assistants and sessions.
public enum QuackSchemaV15: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(15, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var contextWindowTokens: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?
        public var assistantIDString: String?
        public var summary: String?
        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date
        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?
        public var reasoning: String?
        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?
        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?
        public var toolCallId: String?
        public var toolName: String?
        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int
        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String
        public var baseURL: String?
        public var customHeadersJSON: String?
        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double
        public var modelsDevProviderID: String?

        public init(id: UUID, name: String, kindRaw: String, isEnabled: Bool, sortOrder: Int, iconName: String, iconIsCustom: Bool, iconColorName: String, baseURL: String?, customHeadersJSON: String?, retryMaxAttempts: Int, retryBaseDelay: Double, retryMaxDelay: Double, modelsDevProviderID: String?) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.baseURL = baseURL
            self.customHeadersJSON = customHeadersJSON
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
            self.modelsDevProviderID = modelsDevProviderID
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double
        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Schema V16 (Assistant Tool Permission Default)

/// V16 adds an optional tool permission default to assistants and sessions.
public enum QuackSchemaV16: VersionedSchema {
    public nonisolated(unsafe) static var versionIdentifier: Schema.Version = .init(16, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [
            ChatSession.self,
            ChatMessageRecord.self,
            ProviderProfile.self,
            MCPServerConfig.self,
            Assistant.self,
            AgentSkill.self,
        ]
    }

    @Model
    public final class ChatSession {
        public var id: UUID
        public var title: String
        public var createdAt: Date
        public var updatedAt: Date
        public var isArchived: Bool
        public var isPinned: Bool

        public var providerIDString: String?
        public var modelIdentifier: String?
        public var systemPrompt: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var contextWindowTokens: Int?

        @Relationship(deleteRule: .cascade, inverse: \ChatMessageRecord.session)
        public var messages: [ChatMessageRecord] = []

        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionOverridesJSON: String?
        public var toolPermissionRaw: String?
        public var assistantIDString: String?
        public var summary: String?
        public var workingDirectory: String?

        public init(id: UUID = UUID(), title: String = "", createdAt: Date = .init(), updatedAt: Date = .init(), isArchived: Bool = false, isPinned: Bool = false) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.isArchived = isArchived
            self.isPinned = isPinned
        }
    }

    @Model
    public final class ChatMessageRecord {
        public var id: UUID
        public var roleRaw: String
        public var content: String
        public var timestamp: Date
        public var inputTokens: Int?
        public var outputTokens: Int?
        public var reasoningTokens: Int?
        public var reasoning: String?
        public var toolCallsJSON: String?
        public var contentSegmentsJSON: String?
        public var attachmentsJSON: String?
        public var isCompactionSummary: Bool?
        public var compactedMessageCount: Int?
        public var toolCallId: String?
        public var toolName: String?
        public var session: ChatSession?

        public init(id: UUID = UUID(), roleRaw: String = "", content: String = "", timestamp: Date = .init()) {
            self.id = id
            self.roleRaw = roleRaw
            self.content = content
            self.timestamp = timestamp
        }
    }

    @Model
    public final class ProviderProfile {
        public var id: UUID
        public var name: String
        public var kindRaw: String
        public var isEnabled: Bool
        public var sortOrder: Int
        public var iconName: String
        public var iconIsCustom: Bool
        public var iconColorName: String
        public var baseURL: String?
        public var customHeadersJSON: String?
        public var retryMaxAttempts: Int
        public var retryBaseDelay: Double
        public var retryMaxDelay: Double
        public var modelsDevProviderID: String?

        public init(id: UUID, name: String, kindRaw: String, isEnabled: Bool, sortOrder: Int, iconName: String, iconIsCustom: Bool, iconColorName: String, baseURL: String?, customHeadersJSON: String?, retryMaxAttempts: Int, retryBaseDelay: Double, retryMaxDelay: Double, modelsDevProviderID: String?) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.isEnabled = isEnabled
            self.sortOrder = sortOrder
            self.iconName = iconName
            self.iconIsCustom = iconIsCustom
            self.iconColorName = iconColorName
            self.baseURL = baseURL
            self.customHeadersJSON = customHeadersJSON
            self.retryMaxAttempts = retryMaxAttempts
            self.retryBaseDelay = retryBaseDelay
            self.retryMaxDelay = retryMaxDelay
            self.modelsDevProviderID = modelsDevProviderID
        }
    }

    @Model
    public final class MCPServerConfig {
        public var id: UUID
        public var name: String
        public var command: String
        public var argumentsRaw: String
        public var environmentJSON: String?
        public var workingDirectory: String?
        public var isEnabled: Bool
        public var initializationTimeout: Double
        public var toolCallTimeout: Double
        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", command: String = "", argumentsRaw: String = "", isEnabled: Bool = true, initializationTimeout: Double = 30.0, toolCallTimeout: Double = 60.0) {
            self.id = id
            self.name = name
            self.command = command
            self.argumentsRaw = argumentsRaw
            self.isEnabled = isEnabled
            self.initializationTimeout = initializationTimeout
            self.toolCallTimeout = toolCallTimeout
        }
    }

    @Model
    public final class Assistant {
        public var id: UUID
        public var name: String
        public var systemPrompt: String?
        public var providerIDString: String?
        public var modelIdentifier: String?
        public var isDefault: Bool
        public var sortOrder: Int
        public var iconName: String?
        public var colorRaw: String?
        public var temperature: Double?
        public var maxTokens: Int?
        public var reasoningEffort: String?
        public var compactionThreshold: Double?
        public var maxMessages: Int?
        public var maxToolRounds: Int?
        public var enabledMCPServerIDsRaw: String?
        public var enabledBuiltInToolIDsRaw: String?
        public var alwaysEnabledSkillNamesRaw: String?
        public var toolPermissionDefaultsJSON: String?
        public var toolPermissionRaw: String?

        public init(id: UUID = UUID(), name: String = "", isDefault: Bool = false, sortOrder: Int = 0) {
            self.id = id
            self.name = name
            self.isDefault = isDefault
            self.sortOrder = sortOrder
        }
    }

    @Model
    public final class AgentSkill {
        public var id: UUID
        public var name: String
        public var source: String
        public var skillDescription: String?
        public var contentHash: String?
        public var isEnabled: Bool
        public var installedAt: Date
        public var updatedAt: Date
        public var contentPath: String?

        public init(id: UUID = UUID(), name: String = "", source: String = "", isEnabled: Bool = true, installedAt: Date = .init(), updatedAt: Date = .init()) {
            self.id = id
            self.name = name
            self.source = source
            self.isEnabled = isEnabled
            self.installedAt = installedAt
            self.updatedAt = updatedAt
        }
    }
}

// MARK: - Migration Plan

/// Describes the evolution of Quack's schema and how to migrate between versions.
///
/// When adding a new schema version:
/// 1. Define `QuackSchemaV2` (or V3, etc.) with updated nested model classes.
/// 2. Update the live `@Model` classes to match the latest version.
/// 3. Append the new schema to the `schemas` array.
/// 4. Add a migration stage (`.lightweight` or `.custom`) to `stages`.
public enum QuackMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [QuackSchemaV1.self, QuackSchemaV2.self, QuackSchemaV3.self, QuackSchemaV4.self, QuackSchemaV5.self, QuackSchemaV6.self, QuackSchemaV7.self, QuackSchemaV8.self, QuackSchemaV10.self, QuackSchemaV11.self, QuackSchemaV12.self, QuackSchemaV13.self, QuackSchemaV14.self, QuackSchemaV15.self, QuackSchemaV16.self]
    }

    /// Snapshots carried between the V11 → V12 migration closures. Populated
    /// by `willMigrate`, consumed and cleared by `didMigrate`. Migration runs
    /// once, while the container is being created.
    private nonisolated(unsafe) static var profileSnapshotsV12: [ProfileSnapshotV12] = []

    /// Field-for-field copy of a `ProviderProfile` across the V11 → V12
    /// migration, which drops the `requiresAPIKey` column.
    private struct ProfileSnapshotV12: Sendable {
        var id: UUID
        var name: String
        var kindRaw: String
        var isEnabled: Bool
        var sortOrder: Int
        var iconName: String
        var iconIsCustom: Bool
        var iconColorName: String
        var baseURL: String?
        var customHeadersJSON: String?
        var defaultModel: String
        var maxTokens: Int
        var contextWindowSize: Int?
        var reasoningEffort: String?
        var cachingEnabled: Bool
        var retryMaxAttempts: Int
        var retryBaseDelay: Double
        var retryMaxDelay: Double
        var modelsDevProviderID: String?

        init(_ profile: QuackSchemaV11.ProviderProfile) {
            self.id = profile.id
            self.name = profile.name
            self.kindRaw = profile.kindRaw
            self.isEnabled = profile.isEnabled
            self.sortOrder = profile.sortOrder
            self.iconName = profile.iconName
            self.iconIsCustom = profile.iconIsCustom
            self.iconColorName = profile.iconColorName
            self.baseURL = profile.baseURL
            self.customHeadersJSON = profile.customHeadersJSON
            self.defaultModel = profile.defaultModel
            self.maxTokens = profile.maxTokens
            self.contextWindowSize = profile.contextWindowSize
            self.reasoningEffort = profile.reasoningEffort
            self.cachingEnabled = profile.cachingEnabled
            self.retryMaxAttempts = profile.retryMaxAttempts
            self.retryBaseDelay = profile.retryBaseDelay
            self.retryMaxDelay = profile.retryMaxDelay
            self.modelsDevProviderID = profile.modelsDevProviderID
        }

        var restored: QuackSchemaV12.ProviderProfile {
            QuackSchemaV12.ProviderProfile(
                id: id,
                name: name,
                kindRaw: kindRaw,
                isEnabled: isEnabled,
                sortOrder: sortOrder,
                iconName: iconName,
                iconIsCustom: iconIsCustom,
                iconColorName: iconColorName,
                baseURL: baseURL,
                customHeadersJSON: customHeadersJSON,
                defaultModel: defaultModel,
                maxTokens: maxTokens,
                contextWindowSize: contextWindowSize,
                reasoningEffort: reasoningEffort,
                cachingEnabled: cachingEnabled,
                retryMaxAttempts: retryMaxAttempts,
                retryBaseDelay: retryBaseDelay,
                retryMaxDelay: retryMaxDelay,
                modelsDevProviderID: modelsDevProviderID
            )
        }
    }

    /// Snapshots carried between the V13 → V14 migration closures. Populated
    /// by `willMigrate`, consumed and cleared by `didMigrate`. Migration runs
    /// once, while the container is being created.
    private nonisolated(unsafe) static var profileSnapshotsV14: [ProfileSnapshotV14] = []

    /// Field-for-field copy of a `ProviderProfile` across the V13 → V14
    /// migration, which drops the `maxTokens`, `contextWindowSize`, and
    /// `reasoningEffort` columns.
    private struct ProfileSnapshotV14: Sendable {
        var id: UUID
        var name: String
        var kindRaw: String
        var isEnabled: Bool
        var sortOrder: Int
        var iconName: String
        var iconIsCustom: Bool
        var iconColorName: String
        var baseURL: String?
        var customHeadersJSON: String?
        var defaultModel: String
        var cachingEnabled: Bool
        var retryMaxAttempts: Int
        var retryBaseDelay: Double
        var retryMaxDelay: Double
        var modelsDevProviderID: String?

        init(_ profile: QuackSchemaV13.ProviderProfile) {
            self.id = profile.id
            self.name = profile.name
            self.kindRaw = profile.kindRaw
            self.isEnabled = profile.isEnabled
            self.sortOrder = profile.sortOrder
            self.iconName = profile.iconName
            self.iconIsCustom = profile.iconIsCustom
            self.iconColorName = profile.iconColorName
            self.baseURL = profile.baseURL
            self.customHeadersJSON = profile.customHeadersJSON
            self.defaultModel = profile.defaultModel
            self.cachingEnabled = profile.cachingEnabled
            self.retryMaxAttempts = profile.retryMaxAttempts
            self.retryBaseDelay = profile.retryBaseDelay
            self.retryMaxDelay = profile.retryMaxDelay
            self.modelsDevProviderID = profile.modelsDevProviderID
        }

        var restored: QuackSchemaV14.ProviderProfile {
            QuackSchemaV14.ProviderProfile(
                id: id,
                name: name,
                kindRaw: kindRaw,
                isEnabled: isEnabled,
                sortOrder: sortOrder,
                iconName: iconName,
                iconIsCustom: iconIsCustom,
                iconColorName: iconColorName,
                baseURL: baseURL,
                customHeadersJSON: customHeadersJSON,
                defaultModel: defaultModel,
                cachingEnabled: cachingEnabled,
                retryMaxAttempts: retryMaxAttempts,
                retryBaseDelay: retryBaseDelay,
                retryMaxDelay: retryMaxDelay,
                modelsDevProviderID: modelsDevProviderID
            )
        }
    }

    /// Provider values carried between the V14 → V15 migration closures.
    private nonisolated(unsafe) static var profileSnapshotsV15: [ProfileSnapshotV15] = []

    private struct ProfileSnapshotV15: Sendable {
        var id: UUID
        var name: String
        var kindRaw: String
        var isEnabled: Bool
        var sortOrder: Int
        var iconName: String
        var iconIsCustom: Bool
        var iconColorName: String
        var baseURL: String?
        var customHeadersJSON: String?
        var defaultModel: String
        var retryMaxAttempts: Int
        var retryBaseDelay: Double
        var retryMaxDelay: Double
        var modelsDevProviderID: String?

        init(_ profile: QuackSchemaV14.ProviderProfile) {
            id = profile.id
            name = profile.name
            kindRaw = profile.kindRaw
            isEnabled = profile.isEnabled
            sortOrder = profile.sortOrder
            iconName = profile.iconName
            iconIsCustom = profile.iconIsCustom
            iconColorName = profile.iconColorName
            baseURL = profile.baseURL
            customHeadersJSON = profile.customHeadersJSON
            defaultModel = profile.defaultModel
            retryMaxAttempts = profile.retryMaxAttempts
            retryBaseDelay = profile.retryBaseDelay
            retryMaxDelay = profile.retryMaxDelay
            modelsDevProviderID = profile.modelsDevProviderID
        }

        var restored: QuackSchemaV15.ProviderProfile {
            QuackSchemaV15.ProviderProfile(
                id: id,
                name: name,
                kindRaw: kindRaw,
                isEnabled: isEnabled,
                sortOrder: sortOrder,
                iconName: iconName,
                iconIsCustom: iconIsCustom,
                iconColorName: iconColorName,
                baseURL: baseURL,
                customHeadersJSON: customHeadersJSON,
                retryMaxAttempts: retryMaxAttempts,
                retryBaseDelay: retryBaseDelay,
                retryMaxDelay: retryMaxDelay,
                modelsDevProviderID: modelsDevProviderID
            )
        }
    }

    public static var stages: [MigrationStage] {
        [
            // V1 → V2: adds optional columns to ChatMessageRecord, ChatSession, and Assistant.
            .lightweight(fromVersion: QuackSchemaV1.self, toVersion: QuackSchemaV2.self),
            // V2 → V3: adds enabledBuiltInToolIDsRaw to ChatSession and Assistant.
            .lightweight(fromVersion: QuackSchemaV2.self, toVersion: QuackSchemaV3.self),
            // V3 → V4: adds modelsDevProviderID to ProviderProfile.
            .lightweight(fromVersion: QuackSchemaV3.self, toVersion: QuackSchemaV4.self),
            // V4 → V5: adds AgentSkill model, workingDirectory to ChatSession.
            .lightweight(fromVersion: QuackSchemaV4.self, toVersion: QuackSchemaV5.self),
            // V5 → V6: adds summary to ChatSession.
            .lightweight(fromVersion: QuackSchemaV5.self, toVersion: QuackSchemaV6.self),
            // V6 → V7: adds attachmentsJSON to ChatMessageRecord.
            .lightweight(fromVersion: QuackSchemaV6.self, toVersion: QuackSchemaV7.self),
            // V7 → V8: adds compaction fields to ChatMessageRecord.
            .lightweight(fromVersion: QuackSchemaV7.self, toVersion: QuackSchemaV8.self),
            // V8 → V10: drops the Vertex AI columns and deletes all provider
            // profiles, since their stored platform values no longer match
            // the wire-protocol `ProviderPlatform` cases. The built-in profile
            // is re-seeded on launch.
            .custom(
                fromVersion: QuackSchemaV8.self,
                toVersion: QuackSchemaV10.self,
                willMigrate: { context in
                    let profiles = try context.fetch(FetchDescriptor<QuackSchemaV8.ProviderProfile>())
                    for profile in profiles {
                        context.delete(profile)
                    }
                },
                didMigrate: { _ in }
            ),
            // V10 → V11: adds customHeadersJSON to ProviderProfile.
            .lightweight(fromVersion: QuackSchemaV10.self, toVersion: QuackSchemaV11.self),
            // V11 → V12: drops the stored requiresAPIKey column; the flag is
            // derived from the wire protocol. Profiles are re-created with
            // all other fields carried over.
            .custom(
                fromVersion: QuackSchemaV11.self,
                toVersion: QuackSchemaV12.self,
                willMigrate: { context in
                    let profiles = try context.fetch(FetchDescriptor<QuackSchemaV11.ProviderProfile>())
                    Self.profileSnapshotsV12 = profiles.map(ProfileSnapshotV12.init)
                    for profile in profiles {
                        context.delete(profile)
                    }
                },
                didMigrate: { context in
                    for snapshot in Self.profileSnapshotsV12 {
                        context.insert(snapshot.restored)
                    }
                    Self.profileSnapshotsV12 = []
                }
            ),
            // V12 → V13: adds contextWindowTokens to ChatSession.
            .lightweight(fromVersion: QuackSchemaV12.self, toVersion: QuackSchemaV13.self),
            // V13 → V14: drops the maxTokens, contextWindowSize, and
            // reasoningEffort columns from ProviderProfile; model options
            // now live on the persona and session. Profiles are re-created
            // with all other fields carried over.
            .custom(
                fromVersion: QuackSchemaV13.self,
                toVersion: QuackSchemaV14.self,
                willMigrate: { context in
                    let profiles = try context.fetch(FetchDescriptor<QuackSchemaV13.ProviderProfile>())
                    Self.profileSnapshotsV14 = profiles.map(ProfileSnapshotV14.init)
                    for profile in profiles {
                        context.delete(profile)
                    }
                },
                didMigrate: { context in
                    for snapshot in Self.profileSnapshotsV14 {
                        context.insert(snapshot.restored)
                    }
                    Self.profileSnapshotsV14 = []
                }
            ),
            // V14 → V15: removes model selection and prompt caching from
            // ProviderProfile. Existing model defaults move to linked
            // assistants and sessions before profiles are recreated.
            .custom(
                fromVersion: QuackSchemaV14.self,
                toVersion: QuackSchemaV15.self,
                willMigrate: { context in
                    let profiles = try context.fetch(FetchDescriptor<QuackSchemaV14.ProviderProfile>())
                    Self.profileSnapshotsV15 = profiles.map(ProfileSnapshotV15.init)
                    let modelDefaults = Dictionary(
                        uniqueKeysWithValues: Self.profileSnapshotsV15.map { ($0.id.uuidString, $0.defaultModel) }
                    )

                    let assistants = try context.fetch(FetchDescriptor<QuackSchemaV14.Assistant>())
                    for assistant in assistants {
                        guard let model = modelDefaults[assistant.providerIDString ?? ""],
                              !model.isEmpty,
                              assistant.modelIdentifier == nil || assistant.modelIdentifier?.isEmpty == true else { continue }
                        assistant.modelIdentifier = model
                    }

                    let sessions = try context.fetch(FetchDescriptor<QuackSchemaV14.ChatSession>())
                    for session in sessions {
                        guard let model = modelDefaults[session.providerIDString ?? ""],
                              !model.isEmpty,
                              session.modelIdentifier == nil || session.modelIdentifier?.isEmpty == true else { continue }
                        session.modelIdentifier = model
                    }

                    for profile in profiles {
                        context.delete(profile)
                    }
                },
                didMigrate: { context in
                    for snapshot in Self.profileSnapshotsV15 {
                        context.insert(snapshot.restored)
                    }
                    Self.profileSnapshotsV15 = []
                }
            ),
            // V15 → V16: adds optional assistant and session tool permission defaults.
            .lightweight(fromVersion: QuackSchemaV15.self, toVersion: QuackSchemaV16.self),
        ]
    }
}
