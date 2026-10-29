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
import SwiftUI
import InferenceKit

/// The API wire protocol used to communicate with a provider's backend.
///
/// Each case is a wire protocol that InferenceKit can speak, plus the
/// on-device engines that run without a network endpoint. Multiple providers
/// can share a protocol (e.g., OpenAI, OpenRouter, Groq, Together, and a
/// custom proxy are all `.openAIChatCompletions`).
public enum ProviderPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    /// OpenAI Chat Completions API (`POST /chat/completions`)
    case openAIChatCompletions = "openai_chat_completions"

    /// OpenAI Responses API (`POST /responses`)
    case openAIResponses = "openai_responses"

    /// Anthropic Messages API (Claude)
    case anthropicMessages = "anthropic_messages"

    /// Google Gemini `generateContent` API
    case geminiGenerateContent = "gemini_generate_content"

    /// Ollama's native chat API (`POST /api/chat`)
    case ollama = "ollama"

    /// Apple Foundation Models (on-device via FoundationModels framework)
    case foundationModels = "foundation_models"

    /// MLX on-device inference via mlx-swift
    case mlx = "mlx"

    public var id: String { rawValue }

    // MARK: - Display

    public var displayName: String {
        switch self {
        case .openAIChatCompletions: "OpenAI Chat Completions"
        case .openAIResponses: "OpenAI Responses"
        case .anthropicMessages: "Anthropic Messages"
        case .geminiGenerateContent: "Gemini generateContent"
        case .ollama: "Ollama"
        case .foundationModels: "Apple Intelligence"
        case .mlx: "MLX (On-Device)"
        }
    }

    public var icon: Image {
        switch self {
        case .foundationModels: Image(systemName: "apple.intelligence")
        case .openAIChatCompletions, .openAIResponses: Image("openai")
        case .geminiGenerateContent: Image("gemini")
        case .anthropicMessages: Image("anthropic")
        case .ollama: Image("ollama")
        case .mlx: Image(systemName: "cpu")
        }
    }

    /// Whether the icon is a custom asset (as opposed to an SF Symbol).
    /// Custom assets need explicit sizing via `.resizable()` to match SF Symbol scale.
    public var isCustomIcon: Bool {
        switch self {
        case .openAIChatCompletions, .openAIResponses, .geminiGenerateContent, .anthropicMessages, .ollama: true
        case .foundationModels, .mlx: false
        }
    }


    // MARK: - Connection Capabilities

    /// Whether this platform requires an API key by default.
    public var requiresAPIKey: Bool {
        switch self {
        case .openAIChatCompletions, .openAIResponses, .anthropicMessages, .geminiGenerateContent: true
        case .ollama, .foundationModels, .mlx: false
        }
    }

    /// Whether this platform requires a base URL to be configured.
    public var requiresBaseURL: Bool {
        switch self {
        case .openAIChatCompletions, .openAIResponses, .anthropicMessages, .ollama: true
        case .geminiGenerateContent, .foundationModels, .mlx: false
        }
    }

    /// The default base URL for newly created providers of this platform, if any.
    public var defaultBaseURL: String? {
        switch self {
        case .openAIResponses, .openAIChatCompletions: "https://api.openai.com/v1"
        case .anthropicMessages: "https://api.anthropic.com/v1"
        case .ollama: "http://localhost:11434"
        default: nil
        }
    }

    /// Whether this platform supports Anthropic-style prompt caching.
    public var supportsCaching: Bool {
        self == .anthropicMessages
    }

    /// Whether this platform runs on-device. Local engines reject thinking
    /// requests, so reasoning controls are hidden for them.
    public var isLocal: Bool {
        switch self {
        case .mlx, .foundationModels: true
        default: false
        }
    }

    /// Default maxTokens for this platform, sized to accommodate output after reasoning.
    public var defaultMaxTokens: Int {
        switch self {
        case .anthropicMessages: 40_000
        case .geminiGenerateContent: 40_000
        case .openAIChatCompletions, .openAIResponses: 16_384
        case .ollama: 4_096
        case .foundationModels: 4_096
        case .mlx: 4_096
        }
    }

    // MARK: - Registered Engine Factories

    /// Closure registered at app startup to construct an MLX inference engine.
    ///
    /// By using a registered closure instead of a direct import, this file
    /// avoids importing `InferenceKitMLX` / `MLXLMCommon`, keeping Metal-
    /// dependent code out of files that participate in Xcode Previews.
    ///
    /// Parameters: `(container: Any?, model: ModelConfiguration) -> (any InferenceEngine)?`
    public nonisolated(unsafe) static var mlxEngineFactory: ((Any?, ModelConfiguration) -> (any InferenceEngine)?)?

    /// Closure registered at app startup to construct a Foundation Models
    /// inference engine, keeping the FoundationModels framework import out of
    /// this package.
    ///
    /// Parameters: `(model: ModelConfiguration) -> (any InferenceEngine)?`
    public nonisolated(unsafe) static var foundationModelsEngineFactory: ((ModelConfiguration) -> (any InferenceEngine)?)?

    // MARK: - Engine Construction

    /// The InferenceKit provider configuration describing this platform's
    /// endpoint, wire format, and authentication. Returns `nil` for local
    /// platforms and when required connection details are missing.
    ///
    /// - Parameter customHeaders: Extra headers applied to every request,
    ///   after authentication.
    public func providerConfiguration(
        baseURL: URL?,
        apiKey: String?,
        customHeaders: [String: String] = [:]
    ) -> ProviderConfiguration? {
        guard var provider = endpointConfiguration(baseURL: baseURL, apiKey: apiKey) else {
            return nil
        }
        for (name, value) in customHeaders {
            provider.defaultHeaders[name] = value
        }
        return provider
    }

    private func endpointConfiguration(baseURL: URL?, apiKey: String?) -> ProviderConfiguration? {
        switch self {
        case .openAIChatCompletions, .openAIResponses:
            guard let baseURL else { return nil }
            let authentication: Authentication = if let apiKey, !apiKey.isEmpty {
                .bearer(apiKey)
            } else {
                .none
            }
            return ProviderConfiguration(
                id: "openai-compatible",
                displayName: displayName,
                baseURL: baseURL,
                wireFormatID: self == .openAIResponses ? .openAIResponses : .openAIChatCompletions,
                authentication: authentication
            )

        case .anthropicMessages:
            guard let apiKey, !apiKey.isEmpty else { return nil }
            if let baseURL {
                return .anthropic(apiKey: apiKey, baseURL: baseURL)
            }
            return .anthropic(apiKey: apiKey)

        case .geminiGenerateContent:
            guard let apiKey, !apiKey.isEmpty else { return nil }
            return .gemini(apiKey: apiKey)

        case .ollama:
            guard let baseURL else { return nil }
            return .ollama(baseURL: baseURL)

        case .foundationModels, .mlx:
            return nil
        }
    }

    /// Construct an InferenceKit engine for this platform.
    ///
    /// Remote platforms build a `RemoteEngine` from the platform's provider
    /// configuration. Local platforms delegate to engine factories registered
    /// at app startup; returns `nil` when a factory is missing, required
    /// configuration is absent, or (for `.mlx`) no model container is loaded.
    ///
    /// - Parameter mlxContainer: A pre-loaded MLX model container (type-erased).
    ///   Required for `.mlx`, ignored by all other platforms. Must be loaded via
    ///   `MLXModelService` before calling.
    /// - Parameter customHeaders: Extra headers applied to every request,
    ///   after authentication.
    public func makeEngine(
        model: ModelConfiguration,
        baseURL: URL?,
        apiKey: String?,
        customHeaders: [String: String] = [:],
        mlxContainer: Any? = nil
    ) -> (any InferenceEngine)? {
        switch self {
        case .openAIChatCompletions, .openAIResponses, .anthropicMessages, .geminiGenerateContent, .ollama:
            guard let provider = providerConfiguration(
                baseURL: baseURL,
                apiKey: apiKey,
                customHeaders: customHeaders
            ) else {
                return nil
            }
            return RemoteEngine(provider: provider, model: model)

        case .foundationModels:
            return Self.foundationModelsEngineFactory?(model)

        case .mlx:
            guard let mlxContainer else { return nil }
            return Self.mlxEngineFactory?(mlxContainer, model)
        }
    }

    /// The bundled-catalog provider ids to search for a profile's models,
    /// most specific first.
    public func catalogProviderIDs(for profile: ProviderProfile) -> [String] {
        switch self {
        case .anthropicMessages:
            return ["anthropic"]
        case .geminiGenerateContent:
            return ["google"]
        case .openAIChatCompletions, .openAIResponses:
            var candidates: [String] = []
            if let modelsDevProviderID = profile.modelsDevProviderID, !modelsDevProviderID.isEmpty {
                candidates.append(modelsDevProviderID)
            }
            candidates.append("openai")
            return candidates
        case .ollama, .foundationModels, .mlx:
            return []
        }
    }

    /// Fallback model list from the bundled catalog, used when the provider
    /// API is unavailable or does not support model listing.
    public func knownModels(for profile: ProviderProfile) -> [String] {
        switch self {
        case .mlx:
            return mlxDownloadedModelIDsFromDisk()
        case .foundationModels:
            return ["on-device"]
        default:
            for providerID in catalogProviderIDs(for: profile) {
                if let models = ModelCatalog.bundled.providers[providerID], !models.isEmpty {
                    return models.keys.sorted()
                }
            }
            return []
        }
    }
}
