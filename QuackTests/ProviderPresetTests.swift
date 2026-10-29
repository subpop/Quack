import Testing
import Foundation
@testable import Quack

struct ProviderPresetTests {
    @Test func allCasesCount() {
        #expect(ProviderPreset.allCases.count == 6)
    }

    @Test func displayNames() {
        #expect(ProviderPreset.openAI.displayName == "OpenAI")
        #expect(ProviderPreset.anthropic.displayName == "Anthropic")
        #expect(ProviderPreset.mistral.displayName == "Mistral")
        #expect(ProviderPreset.opencode.displayName == "OpenCode")
        #expect(ProviderPreset.ollama.displayName == "Ollama")
        #expect(ProviderPreset.custom.displayName == "Custom")
    }

    @Test func platforms() {
        #expect(ProviderPreset.openAI.platform == .openAIChatCompletions)
        #expect(ProviderPreset.anthropic.platform == .anthropicMessages)
        #expect(ProviderPreset.mistral.platform == .openAIChatCompletions)
        #expect(ProviderPreset.opencode.platform == .openAIChatCompletions)
        #expect(ProviderPreset.ollama.platform == .ollama)
        #expect(ProviderPreset.custom.platform == .openAIChatCompletions)
    }

    @Test func baseURLs() {
        #expect(ProviderPreset.openAI.baseURL == "https://api.openai.com/v1")
        #expect(ProviderPreset.anthropic.baseURL == "https://api.anthropic.com/v1")
        #expect(ProviderPreset.mistral.baseURL == "https://api.mistral.ai/v1")
        #expect(ProviderPreset.opencode.baseURL == "https://opencode.ai/inference/openai/v1")
        #expect(ProviderPreset.ollama.baseURL == "http://localhost:11434")
        #expect(ProviderPreset.custom.baseURL == nil)
    }

    @Test func customHeaders() {
        let expected = ["x-opencode-session": ProviderProfile.sessionIDPlaceholder]
        #expect(ProviderPreset.opencode.customHeaders == expected)
        #expect(ProviderPreset.openAI.customHeaders.isEmpty)
        #expect(ProviderPreset.custom.customHeaders.isEmpty)
    }

    @Test func defaultModels() {
        #expect(ProviderPreset.openAI.defaultModel == "gpt-4o")
        #expect(ProviderPreset.anthropic.defaultModel == "claude-sonnet-4-20250514")
        #expect(ProviderPreset.mistral.defaultModel == "mistral-large-latest")
        #expect(ProviderPreset.opencode.defaultModel == "kimi-k2.7-code")
        #expect(ProviderPreset.ollama.defaultModel == "llama3.2")
        #expect(ProviderPreset.custom.defaultModel == "")
    }

    @Test func maxTokensValues() {
        #expect(ProviderPreset.anthropic.maxTokens == 40_000)
        #expect(ProviderPreset.openAI.maxTokens == 16_384)
        #expect(ProviderPreset.mistral.maxTokens == 8_192)
        #expect(ProviderPreset.opencode.maxTokens == 16_384)
        #expect(ProviderPreset.ollama.maxTokens == 4_096)
    }

    @Test func cachingEnabledOnlyForAnthropic() {
        #expect(ProviderPreset.anthropic.cachingEnabled == true)
        for preset in ProviderPreset.allCases where preset != .anthropic {
            #expect(preset.cachingEnabled == false, "Expected caching disabled for \(preset.displayName)")
        }
    }

    @Test func retryDefaults() {
        for preset in ProviderPreset.allCases {
            #expect(preset.retryMaxAttempts == 3)
            #expect(preset.retryBaseDelay == 1.0)
            #expect(preset.retryMaxDelay == 30.0)
        }
    }

    @Test func modelsDevProviderIDs() {
        #expect(ProviderPreset.openAI.modelsDevProviderID == "openai")
        #expect(ProviderPreset.anthropic.modelsDevProviderID == "anthropic")
        #expect(ProviderPreset.mistral.modelsDevProviderID == "mistral")
        #expect(ProviderPreset.opencode.modelsDevProviderID == "opencode")
        #expect(ProviderPreset.ollama.modelsDevProviderID == nil)
        #expect(ProviderPreset.custom.modelsDevProviderID == nil)
    }

    @Test func reasoningEffortNil() {
        for preset in ProviderPreset.allCases {
            #expect(preset.reasoningEffort == nil)
        }
    }

    @Test func customPresetIsCustomIcon() {
        #expect(ProviderPreset.custom.isCustomIcon == false)
        #expect(ProviderPreset.opencode.isCustomIcon == false)
        #expect(ProviderPreset.openAI.isCustomIcon == true)
        #expect(ProviderPreset.anthropic.isCustomIcon == true)
    }

    @Test func makeProfileCopiesValues() {
        let profile = ProviderPreset.openAI.makeProfile(sortOrder: 5)
        #expect(profile.name == "OpenAI")
        #expect(profile.platform == .openAIChatCompletions)
        #expect(profile.sortOrder == 5)
        #expect(profile.baseURL == "https://api.openai.com/v1")
        #expect(profile.defaultModel == "gpt-4o")
        #expect(profile.maxTokens == 16_384)
        #expect(profile.cachingEnabled == false)
        #expect(profile.modelsDevProviderID == "openai")
    }

    @Test func makeProfileOpencodeSendsSessionHeader() {
        let profile = ProviderPreset.opencode.makeProfile(sortOrder: 2)
        #expect(profile.customHeaders["x-opencode-session"] == ProviderProfile.sessionIDPlaceholder)
        #expect(profile.resolvedCustomHeaders(sessionID: "ses-1")["x-opencode-session"] == "ses-1")
    }

    @Test func makeProfileCustomIsBlank() {
        let profile = ProviderPreset.custom.makeProfile(sortOrder: 0)
        #expect(profile.name == "New Provider")
        #expect(profile.baseURL == nil)
        #expect(profile.defaultModel == "")
        #expect(profile.customHeaders.isEmpty)
        #expect(profile.modelsDevProviderID == nil)
    }

    @Test func makeProfileAnthropicCaching() {
        let profile = ProviderPreset.anthropic.makeProfile(sortOrder: 1)
        #expect(profile.cachingEnabled == true)
        #expect(profile.platform == .anthropicMessages)
    }

    @Test func contextWindowSizes() {
        #expect(ProviderPreset.openAI.contextWindowSize == 128_000)
        #expect(ProviderPreset.anthropic.contextWindowSize == 200_000)
        #expect(ProviderPreset.mistral.contextWindowSize == 128_000)
        #expect(ProviderPreset.opencode.contextWindowSize == 262_144)
        #expect(ProviderPreset.ollama.contextWindowSize == nil)
        #expect(ProviderPreset.custom.contextWindowSize == nil)
    }
}
