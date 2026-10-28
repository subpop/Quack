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
/// This enum represents the shape of the HTTP API and the connection details
/// necessary to talk to a particular class of provider. Multiple providers
/// can share the same platform (e.g., OpenAI, OpenRouter, Groq, Together,
/// and Ollama are all `.openAICompatible`).
public enum ProviderPlatform: String, Codable, CaseIterable, Identifiable, Sendable {
    /// OpenAI Chat Completions API (also used by OpenRouter, Groq, Together, Ollama, etc.)
    case openAICompatible = "openai_compatible"

    /// Anthropic Messages API (Claude)
    case anthropic = "anthropic"

    /// Apple Foundation Models (on-device via FoundationModels framework)
    case foundationModels = "foundation_models"

    /// Google Gemini API (AI Studio)
    case gemini = "gemini"

    /// Gemini models on Google Cloud Vertex AI
    case vertexGemini = "vertex_gemini"

    /// MLX on-device inference via mlx-swift
    case mlx = "mlx"

    public var id: String { rawValue }

    // MARK: - Display

    public var displayName: String {
        switch self {
        case .openAICompatible: "OpenAI Compatible"
        case .anthropic: "Anthropic"
        case .foundationModels: "Apple Intelligence"
        case .gemini: "Gemini"
        case .vertexGemini: "Vertex AI (Gemini)"
        case .mlx: "MLX (On-Device)"
        }
    }

    public var icon: Image {
        switch self {
        case .foundationModels: Image(systemName: "apple.intelligence")
        case .openAICompatible: Image("openai")
        case .gemini: Image("gemini")
        case .anthropic: Image("anthropic")
        case .mlx: Image(systemName: "cpu")
        default: Image(systemName: "cloud")
        }
    }

    /// Whether the icon is a custom asset (as opposed to an SF Symbol).
    /// Custom assets need explicit sizing via `.resizable()` to match SF Symbol scale.
    public var isCustomIcon: Bool {
        switch self {
        case .openAICompatible, .gemini, .anthropic: true
        default: false
        }
    }


    // MARK: - Connection Capabilities

    /// Whether this platform requires an API key by default.
    public var requiresAPIKey: Bool {
        switch self {
        case .openAICompatible, .anthropic, .gemini: true
        case .foundationModels, .vertexGemini, .mlx: false
        }
    }

    /// Whether this platform requires a base URL to be configured.
    public var requiresBaseURL: Bool {
        switch self {
        case .openAICompatible, .anthropic: true
        case .foundationModels, .gemini, .vertexGemini, .mlx: false
        }
    }

    /// The default base URL for newly created providers of this platform, if any.
    public var defaultBaseURL: String? {
        switch self {
        case .anthropic: "https://api.anthropic.com/v1"
        default: nil
        }
    }

    /// Whether this platform supports Anthropic-style prompt caching.
    public var supportsCaching: Bool {
        self == .anthropic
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
        case .anthropic: 40_000
        case .gemini, .vertexGemini: 40_000
        case .openAICompatible: 16_384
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
    /// - Parameter vertexAccessToken: An Application Default Credentials
    ///   access token, required by `.vertexGemini`. The caller fetches it
    ///   (see `GoogleAuthService`); it stays fixed for the lifetime of the
    ///   constructed engine.
    public func providerConfiguration(
        baseURL: URL?,
        apiKey: String?,
        projectID: String?,
        location: String?,
        vertexAccessToken: String?
    ) -> ProviderConfiguration? {
        switch self {
        case .openAICompatible:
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
                wireFormatID: .openAIChatCompletions,
                authentication: authentication
            )

        case .anthropic:
            guard let apiKey, !apiKey.isEmpty else { return nil }
            if let baseURL {
                return .anthropic(apiKey: apiKey, baseURL: baseURL)
            }
            return .anthropic(apiKey: apiKey)

        case .gemini:
            guard let apiKey, !apiKey.isEmpty else { return nil }
            return .gemini(apiKey: apiKey)

        case .vertexGemini:
            guard let projectID, !projectID.isEmpty,
                  let location, !location.isEmpty,
                  let vertexAccessToken, !vertexAccessToken.isEmpty else { return nil }
            guard let url = URL(string: "https://\(location)-aiplatform.googleapis.com/v1/projects/\(projectID)/locations/\(location)/publishers/google") else {
                return nil
            }
            return ProviderConfiguration(
                id: "vertex-gemini",
                displayName: displayName,
                baseURL: url,
                wireFormatID: .geminiGenerateContent,
                authentication: .bearer(vertexAccessToken)
            )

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
    public func makeEngine(
        model: ModelConfiguration,
        baseURL: URL?,
        apiKey: String?,
        projectID: String?,
        location: String?,
        vertexAccessToken: String?,
        mlxContainer: Any? = nil
    ) -> (any InferenceEngine)? {
        switch self {
        case .openAICompatible, .anthropic, .gemini, .vertexGemini:
            guard let provider = providerConfiguration(
                baseURL: baseURL,
                apiKey: apiKey,
                projectID: projectID,
                location: location,
                vertexAccessToken: vertexAccessToken
            ) else { return nil }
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
        case .anthropic:
            return ["anthropic"]
        case .gemini, .vertexGemini:
            return ["google"]
        case .openAICompatible:
            var candidates: [String] = []
            if let modelsDevProviderID = profile.modelsDevProviderID, !modelsDevProviderID.isEmpty {
                candidates.append(modelsDevProviderID)
            }
            candidates.append("openai")
            return candidates
        case .foundationModels, .mlx:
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
            return []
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
