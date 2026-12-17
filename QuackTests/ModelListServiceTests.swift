import Testing
@testable import Quack

struct ModelListServiceTests {
    @Test @MainActor func usesBundledModelsBeforeDiscovery() {
        let profile = ProviderProfile(name: "Anthropic", platform: .anthropicMessages)
        let models = ModelListService().models(for: profile)
        #expect(models == profile.platform.knownModels(for: profile))
        #expect(!models.isEmpty)
    }

    @Test @MainActor func unsupportedCatalogReturnsEmptyList() {
        let profile = ProviderProfile(name: "Ollama", platform: .ollama)
        #expect(ModelListService().models(for: profile).isEmpty)
    }
}
