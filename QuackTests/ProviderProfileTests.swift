import Testing
import Foundation
@testable import Quack

struct ProviderProfileTests {
    @Test func initDefaults() {
        let profile = ProviderProfile(name: "Test", platform: .openAIChatCompletions)
        #expect(profile.name == "Test")
        #expect(profile.platform == .openAIChatCompletions)
        #expect(profile.isEnabled == true)
        #expect(profile.sortOrder == 0)
        #expect(profile.requiresAPIKey == true)
        #expect(profile.defaultModel == "")
        #expect(profile.maxTokens == 4096)
        #expect(profile.cachingEnabled == false)
        #expect(profile.retryMaxAttempts == 3)
        #expect(profile.retryBaseDelay == 1.0)
        #expect(profile.retryMaxDelay == 30.0)
    }

    @Test func customHeadersRoundTrip() {
        let profile = ProviderProfile(name: "Test", platform: .openAIChatCompletions)
        #expect(profile.customHeaders.isEmpty)
        #expect(profile.customHeadersJSON == nil)

        profile.customHeaders = ["x-opencode-session": ProviderProfile.sessionIDPlaceholder]
        #expect(profile.customHeaders == ["x-opencode-session": "{sessionID}"])
        #expect(profile.resolvedCustomHeaders(sessionID: "ses-1")
            == ["x-opencode-session": "ses-1"])

        profile.customHeaders = [:]
        #expect(profile.customHeaders.isEmpty)
        #expect(profile.customHeadersJSON == nil)
    }

    @Test func platformSetterUpdatesIcon() {
        let profile = ProviderProfile(name: "Test", platform: .openAIChatCompletions)
        profile.platform = .anthropicMessages
        #expect(profile.kindRaw == "anthropic_messages")
        #expect(profile.iconName == "anthropic")
        #expect(profile.iconIsCustom == true)
        #expect(profile.iconColorName == "orange")
    }

    @Test func builtInProfiles() {
        let profiles = ProviderProfile.builtInProfiles()
        #expect(!profiles.isEmpty)
        #expect(profiles.contains(where: { $0.platform == .foundationModels }))
    }

    @Test func previewProfiles() {
        let profiles = ProviderProfile.previewProfiles()
        #expect(profiles.count >= 5)
        let platforms = Set(profiles.map(\.platform))
        #expect(platforms.contains(.openAIChatCompletions))
        #expect(platforms.contains(.anthropicMessages))
        #expect(platforms.contains(.foundationModels))
    }

    @Test func iconColor() {
        let profile = ProviderProfile(
            name: "Test", platform: .openAIChatCompletions,
            iconName: "openai", iconIsCustom: true, iconColorName: "green"
        )
        _ = profile.iconColor
    }
}
