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
import InferenceKit
import InferenceKitFoundationModels

@Observable
@MainActor
public final class ProviderService: ProviderServiceProtocol {
    /// The MLX model service, injected at app startup.
    /// Used to load and cache on-device MLX models.
    public var mlxModelService: (any MLXModelProviding)?

    // MARK: - Init

    public init() {}

    /// Resolve the effective ProviderProfile for a chat session, falling back to the first enabled profile.
    public func resolvedProfile(for session: ChatSession, profiles: [ProviderProfile]) -> ProviderProfile? {
        if let sessionProviderID = session.providerID,
           let profile = profiles.first(where: { $0.id == sessionProviderID }) {
            return profile
        }
        return fallbackProfile(from: profiles)
    }

    /// Resolve the effective model identifier for a chat session.
    public func resolvedModel(for session: ChatSession, profiles: [ProviderProfile]) -> String {
        if let model = session.modelIdentifier, !model.isEmpty { return model }
        guard let profile = resolvedProfile(for: session, profiles: profiles) else { return "unknown" }
        return profile.platform.knownModels(for: profile).first ?? "unknown"
    }

    /// Fallback profile when the session has no provider set.
    public func fallbackProfile(from profiles: [ProviderProfile]) -> ProviderProfile? {
        profiles.first(where: \.isEnabled) ?? profiles.first
    }

    /// Resolve the InferenceKit model configuration for a model id, looking
    /// up the bundled catalog under the platform's candidate provider ids.
    ///
    /// OpenAI-compatible gateways serve arbitrary model ids, so the user's
    /// picked id always wins as the wire id. First-party platforms use the
    /// catalog configuration as-is. A nil profile or unknown id falls back
    /// to a custom configuration with unknown capabilities.
    public func modelConfiguration(
        id: String,
        for profile: ProviderProfile?
    ) -> InferenceKit.ModelConfiguration {
        guard let profile else { return .custom(id) }

        // The on-device model is a single catalog entry that lives with its
        // engine; the requested id is kept as the wire id.
        if profile.platform == .foundationModels {
            var config = ModelConfiguration.foundationModels
            config.providerModelID = id
            return config
        }

        for providerID in profile.platform.catalogProviderIDs(for: profile) {
            if var config = ModelCatalog.bundled.model(id, providerID: providerID) {
                if profile.platform == .openAIChatCompletions || profile.platform == .openAIResponses {
                    config.providerModelID = id
                }
                return config
            }
        }

        return .custom(id)
    }

    /// The effective context window for a session, in tokens: the session
    /// override, or the resolved model's catalog limit. Nil when both are
    /// unknown, which disables automatic compaction.
    public func effectiveContextWindow(
        for session: ChatSession,
        profiles: [ProviderProfile]
    ) -> Int? {
        if let override = session.contextWindowTokens, override > 0 {
            return override
        }
        let profile = resolvedProfile(for: session, profiles: profiles)
        let modelID = resolvedModel(for: session, profiles: profiles)
        return modelConfiguration(id: modelID, for: profile).contextWindowTokens
    }

    /// Build an `InferenceClient` for the given session.
    ///
    /// Acts as a bridge: pulls configuration from the `ProviderProfile`,
    /// resolves API keys from the Keychain, and delegates engine construction
    /// to the platform's `makeEngine()` method.
    ///
    /// For MLX providers, the model must be pre-loaded via ``prepareMLXModel(for:profiles:)``
    /// before calling this method. If the model is not yet loaded, returns `nil`.
    public func makeClient(
        for session: ChatSession,
        profiles: [ProviderProfile]
    ) async -> InferenceClient? {
        guard let profile = resolvedProfile(for: session, profiles: profiles),
              profile.isEnabled else {
            return nil
        }

        let modelID = resolvedModel(for: session, profiles: profiles)
        let model = modelConfiguration(id: modelID, for: profile)

        let apiKey: String?
        if profile.platform.requiresAPIKey {
            apiKey = KeychainService.load(key: KeychainService.apiKeyKey(for: profile.id))
        } else {
            apiKey = nil
        }

        // For MLX, resolve the pre-loaded container (type-erased to avoid
        // importing MLXLMCommon in this file).
        let mlxContainer: Any?
        if profile.platform == .mlx {
            mlxContainer = mlxModelService?.cachedContainerAsAny(for: modelID)
        } else {
            mlxContainer = nil
        }

        guard let engine = profile.platform.makeEngine(
            model: model,
            baseURL: Self.resolveBaseURL(from: profile),
            apiKey: apiKey,
            customHeaders: profile.resolvedCustomHeaders(sessionID: session.id.uuidString),
            mlxContainer: mlxContainer
        ) else {
            return nil
        }

        return InferenceClient(engine: engine)
    }

    /// Build generation options for a session, combining session-level
    /// settings and the resolved model's capabilities.
    public func makeGenerationOptions(
        for session: ChatSession,
        profile: ProviderProfile,
        model: InferenceKit.ModelConfiguration
    ) -> GenerationOptions {
        // Max output tokens: the session's value (stamped from the persona or
        // set in the inspector), else the model's catalog default, else the
        // platform default — Anthropic's wire format requires a value.
        let baseMaxTokens: Int
        if let sessionTokens = session.maxTokens, sessionTokens > 0 {
            baseMaxTokens = sessionTokens
        } else if let modelTokens = model.maxOutputTokens, modelTokens > 0 {
            baseMaxTokens = modelTokens
        } else {
            baseMaxTokens = profile.platform.defaultMaxTokens
        }

        // Local platforms have no reasoning support; their engines reject
        // thinking requests.
        let thinking: ThinkingConfiguration?
        if profile.platform.isLocal {
            thinking = nil
        } else {
            thinking = Self.resolveThinking(
                sessionEffort: session.reasoningEffort,
                capability: model.thinking
            )
        }

        var options = GenerationOptions()
        options.temperature = session.temperature
        options.maxOutputTokens = Self.adjustedMaxTokens(
            baseMaxTokens: baseMaxTokens,
            thinking: thinking
        )
        options.thinking = thinking
        // The context window drives Ollama's num_ctx and MLX's KV-cache
        // size; remote wire formats ignore it.
        if let override = session.contextWindowTokens, override > 0 {
            options.contextWindowTokens = override
        } else {
            options.contextWindowTokens = model.contextWindowTokens
        }
        if profile.platform.supportsCaching {
            options.promptCaching = PromptCaching()
        }
        return options
    }

    /// The thinking-token budget a UI effort rung maps to for a budget-era
    /// model, clamped to the model's range. Also the display value for
    /// footnotes next to the reasoning picker. Nil for "none", unset
    /// effort, or models that do not reason via budgets.
    public static func thinkingBudget(
        forEffort effort: String?,
        capability: ThinkingCapability?
    ) -> Int? {
        guard let effort,
              effort != "none",
              let range = capability?.budgetRange else { return nil }
        let budget = effort == "max" ? range.upperBound : thinkingBudgets[effort]
        return budget.map { min(max($0, range.lowerBound), range.upperBound) }
    }

    /// Build a `RetryPolicy` from the profile's stored retry settings.
    public func makeRetryPolicy(for profile: ProviderProfile) -> RetryPolicy {
        RetryPolicy(
            maxAttempts: profile.retryMaxAttempts,
            baseDelay: .seconds(Int64(profile.retryBaseDelay)),
            maxDelay: .seconds(Int64(profile.retryMaxDelay))
        )
    }

    /// Pre-load the MLX model for a session, if applicable.
    ///
    /// This must be called before ``makeClient(for:profiles:)`` when the resolved
    /// provider is an MLX platform. For non-MLX providers, this is a no-op.
    ///
    /// - Throws: If the model download or loading fails.
    public func prepareMLXModel(
        for session: ChatSession,
        profiles: [ProviderProfile]
    ) async throws {
        guard let profile = resolvedProfile(for: session, profiles: profiles),
              profile.platform == .mlx,
              let mlxModelService else {
            return
        }

        let model = resolvedModel(for: session, profiles: profiles)
        try await mlxModelService.loadModel(id: model)
    }

    /// The current MLX load state, forwarded from the model service.
    /// Returns `.idle` if no MLX model service is configured.
    public var mlxLoadState: MLXLoadState {
        mlxModelService?.loadState ?? .idle
    }

    /// Kept for interface compatibility. Clients are no longer cached; each
    /// send builds a fresh one.
    public func invalidateCache() {}

    // MARK: - Private

    /// Parse and validate the profile's base URL.
    private static func resolveBaseURL(from profile: ProviderProfile) -> URL? {
        guard let urlString = profile.baseURL,
              let url = URL(string: urlString) else {
            return nil
        }
        return url
    }

    /// Maps UI effort strings to thinking budget token counts, for models
    /// that reason via token budgets rather than effort levels.
    private static let thinkingBudgets: [String: Int] = [
        "minimal": 1_024,
        "low": 4_096,
        "medium": 8_192,
        "high": 16_384,
        "xhigh": 32_768
    ]

    /// Maps UI reasoning-effort strings to a `ThinkingConfiguration`,
    /// adjusted to what the model supports.
    ///
    /// - Unset effort yields `nil` (the provider default).
    /// - "none" turns reasoning off where the model allows it: an explicit
    ///   `.effort(.none)` for models that take that wire value, `.disabled`
    ///   (parameter omitted or explicitly off, per wire format) for the
    ///   rest. Models whose thinking is always on treat "none" as unset.
    /// - Effort-era models (a `supportedEfforts` list) get the effort snapped
    ///   to the closest supported rung on the effort ladder.
    /// - Budget-era models (a `budgetRange`, no `supportedEfforts`) get a
    ///   token budget from the legacy table, clamped to the model's range;
    ///   "max" maps to the top of the range.
    /// - Models with unknown capabilities pass the effort through
    ///   unvalidated.
    private static func resolveThinking(
        sessionEffort: String?,
        capability: ThinkingCapability?
    ) -> ThinkingConfiguration? {
        guard let effortString = sessionEffort else { return nil }

        if effortString == "none" {
            if let supported = capability?.supportedEfforts, supported.contains(.none) {
                return .effort(.none)
            }
            if capability?.alwaysOn == true { return nil }
            return .disabled
        }

        guard let capability else {
            return ThinkingConfiguration.Effort(rawValue: effortString)
                .map { ThinkingConfiguration.effort($0) }
        }

        // Effort-era: snap to the closest supported effort.
        if let supported = capability.supportedEfforts, !supported.isEmpty {
            let ladder = ThinkingConfiguration.Effort.allCases
            guard let requested = ladder.first(where: { $0.rawValue == effortString }),
                  let requestedIndex = ladder.firstIndex(of: requested)
            else { return nil }

            let closest = supported
                .compactMap { effort -> (effort: ThinkingConfiguration.Effort, distance: Int)? in
                    guard let index = ladder.firstIndex(of: effort) else { return nil }
                    return (effort, abs(index - requestedIndex))
                }
                .min { $0.distance < $1.distance }?
                .effort
            return closest.map { ThinkingConfiguration.effort($0) }
        }

        // Budget-era: map through the legacy table, clamped to the range.
        if capability.budgetRange != nil {
            return Self.thinkingBudget(forEffort: effortString, capability: capability)
                .map { ThinkingConfiguration.budgetedTokens($0) }
        }

        // Capability present but neither era is declared; pass through.
        return ThinkingConfiguration.Effort(rawValue: effortString)
            .map { ThinkingConfiguration.effort($0) }
    }

    /// Budget-era thinking tokens count against the output limit, so the
    /// output budget grows to make room for the requested budget plus room
    /// for the answer.
    private static func adjustedMaxTokens(
        baseMaxTokens: Int,
        thinking: ThinkingConfiguration?
    ) -> Int {
        guard case .budgetedTokens(let budget) = thinking else { return baseMaxTokens }
        let minOutputTokens = 8_192
        return max(baseMaxTokens, budget + minOutputTokens)
    }
}
