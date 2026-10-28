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
        #expect(ProviderPlatform.openAICompatible.rawValue == "openai_compatible")
        #expect(ProviderPlatform.anthropic.rawValue == "anthropic")
        #expect(ProviderPlatform.foundationModels.rawValue == "foundation_models")
        #expect(ProviderPlatform.gemini.rawValue == "gemini")
        #expect(ProviderPlatform.vertexGemini.rawValue == "vertex_gemini")
        #expect(ProviderPlatform.mlx.rawValue == "mlx")
    }

    @Test func identifiers() {
        for platform in ProviderPlatform.allCases {
            #expect(platform.id == platform.rawValue)
        }
    }

    @Test func displayNames() {
        #expect(ProviderPlatform.openAICompatible.displayName == "OpenAI Compatible")
        #expect(ProviderPlatform.anthropic.displayName == "Anthropic")
        #expect(ProviderPlatform.foundationModels.displayName == "Apple Intelligence")
        #expect(ProviderPlatform.gemini.displayName == "Gemini")
        #expect(ProviderPlatform.vertexGemini.displayName == "Vertex AI (Gemini)")
        #expect(ProviderPlatform.mlx.displayName == "MLX (On-Device)")
    }

    @Test func requiresAPIKey() {
        #expect(ProviderPlatform.openAICompatible.requiresAPIKey == true)
        #expect(ProviderPlatform.anthropic.requiresAPIKey == true)
        #expect(ProviderPlatform.gemini.requiresAPIKey == true)
        #expect(ProviderPlatform.foundationModels.requiresAPIKey == false)
        #expect(ProviderPlatform.vertexGemini.requiresAPIKey == false)
        #expect(ProviderPlatform.mlx.requiresAPIKey == false)
    }

    @Test func requiresBaseURL() {
        #expect(ProviderPlatform.openAICompatible.requiresBaseURL == true)
        #expect(ProviderPlatform.anthropic.requiresBaseURL == true)
        #expect(ProviderPlatform.foundationModels.requiresBaseURL == false)
        #expect(ProviderPlatform.gemini.requiresBaseURL == false)
        #expect(ProviderPlatform.vertexGemini.requiresBaseURL == false)
        #expect(ProviderPlatform.mlx.requiresBaseURL == false)
    }

    @Test func defaultBaseURL() {
        #expect(ProviderPlatform.anthropic.defaultBaseURL == "https://api.anthropic.com/v1")
        #expect(ProviderPlatform.openAICompatible.defaultBaseURL == nil)
        #expect(ProviderPlatform.gemini.defaultBaseURL == nil)
        #expect(ProviderPlatform.foundationModels.defaultBaseURL == nil)
    }

    @Test func supportsCaching() {
        #expect(ProviderPlatform.anthropic.supportsCaching == true)
        #expect(ProviderPlatform.vertexGemini.supportsCaching == false)
        #expect(ProviderPlatform.openAICompatible.supportsCaching == false)
        #expect(ProviderPlatform.gemini.supportsCaching == false)
        #expect(ProviderPlatform.foundationModels.supportsCaching == false)
        #expect(ProviderPlatform.mlx.supportsCaching == false)
    }

    @Test func defaultMaxTokens() {
        #expect(ProviderPlatform.anthropic.defaultMaxTokens == 40_000)
        #expect(ProviderPlatform.gemini.defaultMaxTokens == 40_000)
        #expect(ProviderPlatform.vertexGemini.defaultMaxTokens == 40_000)
        #expect(ProviderPlatform.openAICompatible.defaultMaxTokens == 16_384)
        #expect(ProviderPlatform.foundationModels.defaultMaxTokens == 4_096)
        #expect(ProviderPlatform.mlx.defaultMaxTokens == 4_096)
    }

    @Test @MainActor func knownModelsFromBundledCatalog() {
        let openAIProfile = ProviderProfile(name: "OpenAI", platform: .openAICompatible)
        #expect(ProviderPlatform.openAICompatible.knownModels(for: openAIProfile).contains("gpt-6-sol"))

        let anthropicProfile = ProviderProfile(name: "Anthropic", platform: .anthropic)
        #expect(ProviderPlatform.anthropic.knownModels(for: anthropicProfile).contains("claude-sonnet-4-5"))

        let geminiProfile = ProviderProfile(name: "Gemini", platform: .gemini)
        #expect(!ProviderPlatform.gemini.knownModels(for: geminiProfile).isEmpty)

        let vertexProfile = ProviderProfile(name: "Vertex", platform: .vertexGemini)
        #expect(!ProviderPlatform.vertexGemini.knownModels(for: vertexProfile).isEmpty)

        let localProfile = ProviderProfile(name: "Local", platform: .foundationModels)
        #expect(ProviderPlatform.foundationModels.knownModels(for: localProfile).isEmpty)
    }

    @Test @MainActor func knownModelsPreferModelsDevProviderID() {
        let gateway = ProviderProfile(name: "Gateway", platform: .openAICompatible)
        gateway.modelsDevProviderID = "anthropic"
        let models = ProviderPlatform.openAICompatible.knownModels(for: gateway)
        #expect(models.contains("claude-sonnet-4-5"))
        #expect(!models.contains("gpt-6-sol"))
    }

    @Test @MainActor func catalogProviderIDsOrder() {
        let gateway = ProviderProfile(name: "Gateway", platform: .openAICompatible)
        gateway.modelsDevProviderID = "anthropic"
        #expect(ProviderPlatform.openAICompatible.catalogProviderIDs(for: gateway) == ["anthropic", "openai"])
        #expect(ProviderPlatform.openAICompatible.catalogProviderIDs(for: ProviderProfile(name: "Plain", platform: .openAICompatible)) == ["openai"])

        #expect(ProviderPlatform.anthropic.catalogProviderIDs(for: ProviderProfile(name: "A", platform: .anthropic)) == ["anthropic"])
        #expect(ProviderPlatform.mlx.catalogProviderIDs(for: ProviderProfile(name: "M", platform: .mlx)) == [])
    }

    @Test func allCasesCount() {
        #expect(ProviderPlatform.allCases.count == 6)
    }

    @Test func codableRoundTrip() throws {
        for platform in ProviderPlatform.allCases {
            let data = try JSONEncoder().encode(platform)
            let decoded = try JSONDecoder().decode(ProviderPlatform.self, from: data)
            #expect(decoded == platform)
        }
    }

    @Test func isCustomIcon() {
        #expect(ProviderPlatform.openAICompatible.isCustomIcon == true)
        #expect(ProviderPlatform.gemini.isCustomIcon == true)
        #expect(ProviderPlatform.anthropic.isCustomIcon == true)
        #expect(ProviderPlatform.foundationModels.isCustomIcon == false)
        #expect(ProviderPlatform.mlx.isCustomIcon == false)
    }

    // MARK: - Provider Configuration

    @Test func providerConfigurationRequiresConnectionDetails() {
        #expect(ProviderPlatform.openAICompatible.providerConfiguration(
            baseURL: nil, apiKey: "key", projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.anthropic.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.gemini.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.vertexGemini.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.foundationModels.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.mlx.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
    }

    @Test func providerConfigurationBuiltWhenConfigured() {
        let baseURL = URL(string: "https://api.openai.com/v1")
        #expect(ProviderPlatform.openAICompatible.providerConfiguration(
            baseURL: baseURL, apiKey: "key", projectID: nil, location: nil, vertexAccessToken: nil) != nil)
        // Ollama-style: no API key required
        #expect(ProviderPlatform.openAICompatible.providerConfiguration(
            baseURL: baseURL, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) != nil)
        #expect(ProviderPlatform.anthropic.providerConfiguration(
            baseURL: nil, apiKey: "key", projectID: nil, location: nil, vertexAccessToken: nil) != nil)
        #expect(ProviderPlatform.gemini.providerConfiguration(
            baseURL: nil, apiKey: "key", projectID: nil, location: nil, vertexAccessToken: nil) != nil)
    }

    @Test func vertexGeminiRequiresProjectLocationAndToken() {
        #expect(ProviderPlatform.vertexGemini.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: "proj", location: nil, vertexAccessToken: "token") == nil)
        #expect(ProviderPlatform.vertexGemini.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: nil, location: "us-central1", vertexAccessToken: "token") == nil)
        #expect(ProviderPlatform.vertexGemini.providerConfiguration(
            baseURL: nil, apiKey: nil, projectID: "proj", location: "us-central1", vertexAccessToken: "token") != nil)
    }

    // MARK: - Engine Construction

    @Test func makeEngineBuildsRemoteEngineWhenConfigured() {
        let engine = ProviderPlatform.openAICompatible.makeEngine(
            model: .custom("gpt-4o"),
            baseURL: URL(string: "https://api.openai.com/v1"),
            apiKey: "key",
            projectID: nil,
            location: nil,
            vertexAccessToken: nil
        )
        #expect(engine != nil)
    }

    @Test func makeEngineReturnsNilWithoutFactoryOrContainer() {
        #expect(ProviderPlatform.foundationModels.makeEngine(
            model: .custom("foundation-model"),
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil) == nil)
        #expect(ProviderPlatform.mlx.makeEngine(
            model: .custom("mlx-community/test"),
            baseURL: nil, apiKey: nil, projectID: nil, location: nil, vertexAccessToken: nil,
            mlxContainer: nil) == nil)
    }
}
