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
@testable import Quack

struct ProviderPlatformTests {
    @Test func rawValues() {
        #expect(ProviderPlatform.openAIChatCompletions.rawValue == "openai_chat_completions")
        #expect(ProviderPlatform.openAIResponses.rawValue == "openai_responses")
        #expect(ProviderPlatform.anthropicMessages.rawValue == "anthropic_messages")
        #expect(ProviderPlatform.geminiGenerateContent.rawValue == "gemini_generate_content")
        #expect(ProviderPlatform.ollama.rawValue == "ollama")
        #expect(ProviderPlatform.foundationModels.rawValue == "foundation_models")
        #expect(ProviderPlatform.mlx.rawValue == "mlx")
    }

    @Test func identifiers() {
        for platform in ProviderPlatform.allCases {
            #expect(platform.id == platform.rawValue)
        }
    }

    @Test func displayNames() {
        #expect(ProviderPlatform.openAIChatCompletions.displayName == "OpenAI Chat Completions")
        #expect(ProviderPlatform.openAIResponses.displayName == "OpenAI Responses")
        #expect(ProviderPlatform.anthropicMessages.displayName == "Anthropic Messages")
        #expect(ProviderPlatform.geminiGenerateContent.displayName == "Gemini generateContent")
        #expect(ProviderPlatform.ollama.displayName == "Ollama")
        #expect(ProviderPlatform.foundationModels.displayName == "Apple Intelligence")
        #expect(ProviderPlatform.mlx.displayName == "MLX (On-Device)")
    }

    @Test func requiresAPIKey() {
        #expect(ProviderPlatform.openAIChatCompletions.requiresAPIKey == true)
        #expect(ProviderPlatform.openAIResponses.requiresAPIKey == true)
        #expect(ProviderPlatform.anthropicMessages.requiresAPIKey == true)
        #expect(ProviderPlatform.geminiGenerateContent.requiresAPIKey == true)
        #expect(ProviderPlatform.ollama.requiresAPIKey == false)
        #expect(ProviderPlatform.foundationModels.requiresAPIKey == false)
        #expect(ProviderPlatform.mlx.requiresAPIKey == false)
    }

    @Test func requiresBaseURL() {
        #expect(ProviderPlatform.openAIChatCompletions.requiresBaseURL == true)
        #expect(ProviderPlatform.openAIResponses.requiresBaseURL == true)
        #expect(ProviderPlatform.anthropicMessages.requiresBaseURL == true)
        #expect(ProviderPlatform.ollama.requiresBaseURL == true)
        #expect(ProviderPlatform.geminiGenerateContent.requiresBaseURL == false)
        #expect(ProviderPlatform.foundationModels.requiresBaseURL == false)
        #expect(ProviderPlatform.mlx.requiresBaseURL == false)
    }

    @Test func defaultBaseURL() {
        #expect(ProviderPlatform.anthropicMessages.defaultBaseURL == "https://api.anthropic.com/v1")
        #expect(ProviderPlatform.ollama.defaultBaseURL == "http://localhost:11434")
        #expect(ProviderPlatform.openAIChatCompletions.defaultBaseURL == "https://api.openai.com/v1")
        #expect(ProviderPlatform.openAIResponses.defaultBaseURL == "https://api.openai.com/v1")
        #expect(ProviderPlatform.geminiGenerateContent.defaultBaseURL == nil)
        #expect(ProviderPlatform.foundationModels.defaultBaseURL == nil)
    }

    @Test func supportsCaching() {
        #expect(ProviderPlatform.anthropicMessages.supportsCaching == true)
        #expect(ProviderPlatform.openAIChatCompletions.supportsCaching == false)
        #expect(ProviderPlatform.openAIResponses.supportsCaching == false)
        #expect(ProviderPlatform.geminiGenerateContent.supportsCaching == false)
        #expect(ProviderPlatform.ollama.supportsCaching == false)
        #expect(ProviderPlatform.foundationModels.supportsCaching == false)
        #expect(ProviderPlatform.mlx.supportsCaching == false)
    }

    @Test func defaultMaxTokens() {
        #expect(ProviderPlatform.anthropicMessages.defaultMaxTokens == 40_000)
        #expect(ProviderPlatform.geminiGenerateContent.defaultMaxTokens == 40_000)
        #expect(ProviderPlatform.openAIChatCompletions.defaultMaxTokens == 16_384)
        #expect(ProviderPlatform.openAIResponses.defaultMaxTokens == 16_384)
        #expect(ProviderPlatform.ollama.defaultMaxTokens == 4_096)
        #expect(ProviderPlatform.foundationModels.defaultMaxTokens == 4_096)
        #expect(ProviderPlatform.mlx.defaultMaxTokens == 4_096)
    }

    @Test @MainActor func knownModelsFromBundledCatalog() {
        let openAIProfile = ProviderProfile(name: "OpenAI", platform: .openAIChatCompletions)
        #expect(ProviderPlatform.openAIChatCompletions.knownModels(for: openAIProfile).contains("gpt-6-sol"))

        let anthropicProfile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        #expect(ProviderPlatform.anthropicMessages.knownModels(for: anthropicProfile).contains("claude-sonnet-4-5"))

        let geminiProfile = ProviderProfile(name: "Gemini", platform: .geminiGenerateContent)
        #expect(!ProviderPlatform.geminiGenerateContent.knownModels(for: geminiProfile).isEmpty)

        let ollamaProfile = ProviderProfile(name: "Ollama", platform: .ollama)
        #expect(ProviderPlatform.ollama.knownModels(for: ollamaProfile).isEmpty)

        let localProfile = ProviderProfile(name: "Local", platform: .foundationModels)
        #expect(ProviderPlatform.foundationModels.knownModels(for: localProfile) == ["on-device"])
    }

    @Test @MainActor func knownModelsPreferModelsDevProviderID() {
        let gateway = ProviderProfile(name: "Gateway", platform: .openAIChatCompletions)
        gateway.modelsDevProviderID = "anthropic"
        let models = ProviderPlatform.openAIChatCompletions.knownModels(for: gateway)
        #expect(models.contains("claude-sonnet-4-5"))
        #expect(!models.contains("gpt-6-sol"))
    }

    @Test @MainActor func catalogProviderIDsOrder() {
        let gateway = ProviderProfile(name: "Gateway", platform: .openAIChatCompletions)
        gateway.modelsDevProviderID = "anthropic"
        #expect(ProviderPlatform.openAIChatCompletions.catalogProviderIDs(for: gateway) == ["anthropic", "openai"])
        #expect(ProviderPlatform.openAIChatCompletions.catalogProviderIDs(for: ProviderProfile(name: "Plain", platform: .openAIChatCompletions)) == ["openai"])

        #expect(ProviderPlatform.anthropicMessages.catalogProviderIDs(for: ProviderProfile(name: "A", platform: .anthropicMessages)) == ["anthropic"])
        #expect(ProviderPlatform.mlx.catalogProviderIDs(for: ProviderProfile(name: "M", platform: .mlx)) == [])
    }

    @Test func allCasesCount() {
        #expect(ProviderPlatform.allCases.count == 7)
    }

    @Test func codableRoundTrip() throws {
        for platform in ProviderPlatform.allCases {
            let data = try JSONEncoder().encode(platform)
            let decoded = try JSONDecoder().decode(ProviderPlatform.self, from: data)
            #expect(decoded == platform)
        }
    }

    @Test func isCustomIcon() {
        #expect(ProviderPlatform.openAIChatCompletions.isCustomIcon == true)
        #expect(ProviderPlatform.geminiGenerateContent.isCustomIcon == true)
        #expect(ProviderPlatform.anthropicMessages.isCustomIcon == true)
        #expect(ProviderPlatform.ollama.isCustomIcon == true)
        #expect(ProviderPlatform.foundationModels.isCustomIcon == false)
        #expect(ProviderPlatform.mlx.isCustomIcon == false)
    }

    // MARK: - Provider Configuration

    @Test func providerConfigurationRequiresConnectionDetails() {
        #expect(ProviderPlatform.openAIChatCompletions.providerConfiguration(
            baseURL: nil, apiKey: "key") == nil)
        #expect(ProviderPlatform.openAIResponses.providerConfiguration(
            baseURL: nil, apiKey: "key") == nil)
        #expect(ProviderPlatform.anthropicMessages.providerConfiguration(
            baseURL: nil, apiKey: nil) == nil)
        #expect(ProviderPlatform.geminiGenerateContent.providerConfiguration(
            baseURL: nil, apiKey: nil) == nil)
        #expect(ProviderPlatform.ollama.providerConfiguration(
            baseURL: nil, apiKey: nil) == nil)
        #expect(ProviderPlatform.foundationModels.providerConfiguration(
            baseURL: nil, apiKey: nil) == nil)
        #expect(ProviderPlatform.mlx.providerConfiguration(
            baseURL: nil, apiKey: nil) == nil)
    }

    @Test func providerConfigurationBuiltWhenConfigured() {
        let baseURL = URL(string: "https://api.openai.com/v1")
        #expect(ProviderPlatform.openAIChatCompletions.providerConfiguration(
            baseURL: baseURL, apiKey: "key") != nil)
        #expect(ProviderPlatform.openAIResponses.providerConfiguration(
            baseURL: baseURL, apiKey: "key") != nil)
        // Gateway-style: no API key required
        #expect(ProviderPlatform.openAIChatCompletions.providerConfiguration(
            baseURL: baseURL, apiKey: nil) != nil)
        #expect(ProviderPlatform.anthropicMessages.providerConfiguration(
            baseURL: nil, apiKey: "key") != nil)
        #expect(ProviderPlatform.geminiGenerateContent.providerConfiguration(
            baseURL: nil, apiKey: "key") != nil)
        #expect(ProviderPlatform.ollama.providerConfiguration(
            baseURL: URL(string: "http://localhost:11434"), apiKey: nil) != nil)
    }

    @Test func openAIResponsesUsesResponsesWireFormat() {
        let config = ProviderPlatform.openAIResponses.providerConfiguration(
            baseURL: URL(string: "https://api.openai.com/v1"), apiKey: "key")
        #expect(config?.wireFormatID == .openAIResponses)
    }

    @Test func ollamaUsesNativeWireFormat() {
        let config = ProviderPlatform.ollama.providerConfiguration(
            baseURL: URL(string: "http://localhost:11434"), apiKey: nil)
        #expect(config?.wireFormatID == .ollama)
    }

    @Test func providerConfigurationMergesCustomHeaders() {
        let baseURL = URL(string: "https://opencode.ai/zen/go/v1")
        let config = ProviderPlatform.openAIChatCompletions.providerConfiguration(
            baseURL: baseURL,
            apiKey: "key",
            customHeaders: ["x-opencode-session": "ses-1", "x-custom": "value"])
        #expect(config?.defaultHeaders["x-opencode-session"] == "ses-1")
        #expect(config?.defaultHeaders["x-custom"] == "value")

        let plain = ProviderPlatform.openAIChatCompletions.providerConfiguration(
            baseURL: baseURL, apiKey: "key")
        #expect(plain?.defaultHeaders.isEmpty == true)
    }

    // MARK: - Engine Construction

    @Test func makeEngineBuildsRemoteEngineWhenConfigured() {
        let engine = ProviderPlatform.openAIChatCompletions.makeEngine(
            model: .custom("gpt-4o"),
            baseURL: URL(string: "https://api.openai.com/v1"),
            apiKey: "key"
        )
        #expect(engine != nil)
    }

    @Test func makeEngineReturnsNilWithoutFactoryOrContainer() {
        #expect(ProviderPlatform.foundationModels.makeEngine(
            model: .custom("foundation-model"),
            baseURL: nil, apiKey: nil) == nil)
        #expect(ProviderPlatform.mlx.makeEngine(
            model: .custom("mlx-community/test"),
            baseURL: nil, apiKey: nil,
            mlxContainer: nil) == nil)
    }
}
