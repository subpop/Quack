import Testing
import Foundation
import InferenceKit
@testable import Quack

struct ProviderServiceTests {
    @Test @MainActor func fallbackProfileReturnsFirstEnabled() {
        let service = ProviderService()
        let p1 = ProviderProfile(name: "Disabled", platform: .openAIChatCompletions)
        p1.isEnabled = false
        let p2 = ProviderProfile(name: "Enabled", platform: .anthropicMessages)
        p2.isEnabled = true

        let result = service.fallbackProfile(from: [p1, p2])
        #expect(result?.name == "Enabled")
    }

    @Test @MainActor func fallbackProfileReturnsFirstWhenNoneEnabled() {
        let service = ProviderService()
        let p1 = ProviderProfile(name: "Disabled1", platform: .openAIChatCompletions)
        p1.isEnabled = false
        let p2 = ProviderProfile(name: "Disabled2", platform: .anthropicMessages)
        p2.isEnabled = false

        let result = service.fallbackProfile(from: [p1, p2])
        #expect(result?.name == "Disabled1")
    }

    @Test @MainActor func fallbackProfileReturnsNilForEmptyList() {
        let service = ProviderService()
        let result = service.fallbackProfile(from: [])
        #expect(result == nil)
    }

    @Test @MainActor func resolvedModelFromSession() {
        let service = ProviderService()
        let session = ChatSession()
        session.modelIdentifier = "gpt-4o-mini"

        let model = service.resolvedModel(for: session, profiles: [])
        #expect(model == "gpt-4o-mini")
    }

    @Test @MainActor func resolvedModelFallsBackToCatalog() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Apple Intelligence", platform: .foundationModels)
        let session = ChatSession()
        session.providerID = profile.id

        #expect(service.resolvedModel(for: session, profiles: [profile]) == "on-device")
    }

    @Test @MainActor func resolvedModelFallsBackToUnknown() {
        let service = ProviderService()
        let session = ChatSession()
        let model = service.resolvedModel(for: session, profiles: [])
        #expect(model == "unknown")
    }

    @Test @MainActor func resolvedProfileFromSession() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let session = ChatSession()
        session.providerID = profile.id

        let resolved = service.resolvedProfile(for: session, profiles: [profile])
        #expect(resolved?.id == profile.id)
    }

    @Test @MainActor func resolvedProfileFallsBack() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Default", platform: .openAIChatCompletions)
        let session = ChatSession()

        let resolved = service.resolvedProfile(for: session, profiles: [profile])
        #expect(resolved?.id == profile.id)
    }

    @Test @MainActor func mlxLoadStateIdle() {
        let service = ProviderService()
        if case .idle = service.mlxLoadState {} else {
            Issue.record("Expected idle MLX load state")
        }
    }

    @Test @MainActor func invalidateCache() {
        let service = ProviderService()
        service.invalidateCache()
    }

    // MARK: - Thinking resolution

    /// Builds options for a session that requests `effort` against `model`.
    private func thinkingOptions(
        effort: String?,
        model: ModelConfiguration
    ) -> GenerationOptions {
        let profile = ProviderProfile(name: "Test", platform: .anthropicMessages)
        let session = ChatSession()
        session.reasoningEffort = effort
        return ProviderService().makeGenerationOptions(for: session, profile: profile, model: model)
    }

    @Test @MainActor func noneEffortBecomesExplicitNoneWhenModelSupportsIt() throws {
        let model = try #require(ModelCatalog.bundled.model("gpt-6-sol", providerID: "openai"))
        let options = thinkingOptions(effort: "none", model: model)
        #expect(options.thinking == .effort(.none))
    }

    @Test @MainActor func noneEffortBecomesDisabledForEffortModelsWithoutNone() throws {
        let model = try #require(ModelCatalog.bundled.model("gpt-5", providerID: "openai"))
        let options = thinkingOptions(effort: "none", model: model)
        #expect(options.thinking == .disabled)
    }

    @Test @MainActor func noneEffortBecomesNilWhenThinkingIsAlwaysOn() throws {
        let model = try #require(ModelCatalog.bundled.model("claude-opus-5-5", providerID: "anthropic"))
        let options = thinkingOptions(effort: "none", model: model)
        #expect(options.thinking == nil)
    }

    @Test @MainActor func noneEffortBecomesDisabledForBudgetModels() throws {
        let model = try #require(ModelCatalog.bundled.model("claude-sonnet-4-5", providerID: "anthropic"))
        let options = thinkingOptions(effort: "none", model: model)
        #expect(options.thinking == .disabled)
    }

    @Test @MainActor func noneEffortBecomesDisabledForUnknownModels() {
        let options = thinkingOptions(effort: "none", model: .custom("mystery-model"))
        #expect(options.thinking == .disabled)
    }

    @Test @MainActor func nilEffortSendsNoThinkingConfiguration() throws {
        let model = try #require(ModelCatalog.bundled.model("gpt-5", providerID: "openai"))
        let options = thinkingOptions(effort: nil, model: model)
        #expect(options.thinking == nil)
    }

    @Test @MainActor func effortSnapsToClosestSupportedRung() throws {
        // gpt-5 supports low/medium/high; "max" snaps down to high.
        let model = try #require(ModelCatalog.bundled.model("gpt-5", providerID: "openai"))
        let options = thinkingOptions(effort: "max", model: model)
        #expect(options.thinking == .effort(.high))
    }

    @Test @MainActor func budgetEffortMapsThroughLegacyTable() throws {
        let model = try #require(ModelCatalog.bundled.model("claude-sonnet-4-5", providerID: "anthropic"))
        let options = thinkingOptions(effort: "high", model: model)
        #expect(options.thinking == .budgetedTokens(16_384))
        // Budget-era thinking counts against the output limit; the budget
        // grows to fit.
        #expect(options.maxOutputTokens ?? 0 >= 16_384 + 8_192)
    }

    @Test @MainActor func maxEffortMapsToBudgetRangeCeiling() throws {
        let model = try #require(ModelCatalog.bundled.model("claude-sonnet-4-5", providerID: "anthropic"))
        let options = thinkingOptions(effort: "max", model: model)
        #expect(options.thinking == .budgetedTokens(64_000))
    }

    @Test @MainActor func unknownModelPassesEffortThrough() {
        let options = thinkingOptions(effort: "medium", model: .custom("mystery-model"))
        #expect(options.thinking == .effort(.medium))
    }

    // MARK: - Generation options

    @Test @MainActor func sessionMaxTokensOverrideModelAndPlatform() {
        let profile = ProviderProfile(name: "Test", platform: .anthropicMessages)
        let session = ChatSession()
        session.maxTokens = 2_048
        let model = ModelConfiguration(id: "test-model", maxOutputTokens: 32_768)

        let options = ProviderService().makeGenerationOptions(for: session, profile: profile, model: model)

        #expect(options.maxOutputTokens == 2_048)
    }

    @Test @MainActor func modelMaxOutputTokensUsedWhenSessionUnset() {
        let profile = ProviderProfile(name: "Test", platform: .anthropicMessages)
        let session = ChatSession()
        let model = ModelConfiguration(id: "test-model", maxOutputTokens: 32_768)

        let options = ProviderService().makeGenerationOptions(for: session, profile: profile, model: model)

        #expect(options.maxOutputTokens == 32_768)
    }

    @Test @MainActor func platformMaxTokensUsedWhenModelUnknown() {
        let profile = ProviderProfile(name: "Test", platform: .anthropicMessages)
        let session = ChatSession()

        let options = ProviderService().makeGenerationOptions(for: session, profile: profile, model: .custom("mystery-model"))

        #expect(options.maxOutputTokens == 40_000)
    }

    @Test @MainActor func contextWindowPropagatesFromSessionOverride() {
        let profile = ProviderProfile(name: "Test", platform: .ollama)
        let session = ChatSession()
        session.contextWindowTokens = 8_192
        let model = ModelConfiguration(id: "test-model", contextWindowTokens: 200_000)

        let options = ProviderService().makeGenerationOptions(for: session, profile: profile, model: model)

        #expect(options.contextWindowTokens == 8_192)
    }

    @Test @MainActor func contextWindowPropagatesFromModelWhenSessionUnset() {
        let profile = ProviderProfile(name: "Test", platform: .ollama)
        let session = ChatSession()
        let model = ModelConfiguration(id: "test-model", contextWindowTokens: 200_000)

        let options = ProviderService().makeGenerationOptions(for: session, profile: profile, model: model)

        #expect(options.contextWindowTokens == 200_000)
    }

    @Test @MainActor func promptCachingFollowsProtocolSupport() {
        let service = ProviderService()
        let session = ChatSession()
        let anthropic = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let openAI = ProviderProfile(name: "OpenAI", platform: .openAIChatCompletions)
        let model = ModelConfiguration(id: "test-model")

        let anthropicOptions = service.makeGenerationOptions(for: session, profile: anthropic, model: model)
        let openAIOptions = service.makeGenerationOptions(for: session, profile: openAI, model: model)

        #expect(anthropicOptions.promptCaching != nil)
        #expect(openAIOptions.promptCaching == nil)
    }

    // MARK: - Effective context window

    @Test @MainActor func effectiveContextWindowPrefersSessionOverride() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let session = ChatSession()
        session.providerID = profile.id
        session.modelIdentifier = "claude-sonnet-4-5"
        session.contextWindowTokens = 8_192

        #expect(service.effectiveContextWindow(for: session, profiles: [profile]) == 8_192)
    }

    @Test @MainActor func effectiveContextWindowFromCatalog() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let session = ChatSession()
        session.providerID = profile.id
        session.modelIdentifier = "claude-sonnet-4-5"

        #expect(service.effectiveContextWindow(for: session, profiles: [profile]) == 200_000)
    }

    @Test @MainActor func effectiveContextWindowForOnDeviceModel() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Apple Intelligence", platform: .foundationModels)
        let session = ChatSession()
        session.providerID = profile.id

        #expect(service.effectiveContextWindow(for: session, profiles: [profile]) == 4_096)
    }

    @Test @MainActor func effectiveContextWindowNilForUnknownModel() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Gateway", platform: .openAIChatCompletions)
        let session = ChatSession()
        session.providerID = profile.id
        session.modelIdentifier = "mystery-model"

        #expect(service.effectiveContextWindow(for: session, profiles: [profile]) == nil)
    }

    // MARK: - Model configuration lookup

    @Test @MainActor func modelConfigurationResolvesCatalogEntries() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let model = service.modelConfiguration(id: "claude-sonnet-4-5", for: profile)
        #expect(model.displayName == "Claude Sonnet 4.5")
        #expect(model.thinking?.budgetRange == 1_024...64_000)
    }

    @Test @MainActor func modelConfigurationFallsBackToCustom() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let model = service.modelConfiguration(id: "mystery-model", for: profile)
        #expect(model.id == "mystery-model")
        #expect(model.thinking == nil)
    }

    @Test @MainActor func modelConfigurationHandlesNilProfile() {
        let service = ProviderService()
        let model = service.modelConfiguration(id: "mystery-model", for: nil)
        #expect(model.id == "mystery-model")
        #expect(model.thinking == nil)
    }

    @Test @MainActor func modelConfigurationPrefersModelsDevProviderID() {
        let service = ProviderService()
        let profile = ProviderProfile(name: "Gateway", platform: .openAIChatCompletions)
        profile.modelsDevProviderID = "anthropic"
        let model = service.modelConfiguration(id: "claude-sonnet-4-5", for: profile)
        #expect(model.displayName == "Claude Sonnet 4.5")
        // OpenAI-compatible gateways keep the user's id as the wire id.
        #expect(model.providerModelID == "claude-sonnet-4-5")
    }
}
