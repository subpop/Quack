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

/// Quick-fill templates for common LLM providers.
///
/// Every persisted `ProviderProfile` is a custom provider: behavior derives
/// from the profile's own fields and wire protocol, never from its origin.
/// A preset is nothing more than a set of values copied into a new profile
/// at creation time, which the user can then edit freely. The `custom` case
/// is the degenerate template: a blank provider.
public enum ProviderPreset: String, CaseIterable, Identifiable, Sendable {
    case openAI
    case anthropic
    case mistral
    case opencode
    case ollama
    case custom

    public var id: String { rawValue }

    // MARK: - Display

    public var displayName: String {
        switch self {
        case .openAI:    "OpenAI"
        case .anthropic: "Anthropic"
        case .mistral:   "Mistral"
        case .opencode:  "OpenCode"
        case .ollama:    "Ollama"
        case .custom:    "Custom"
        }
    }

    public var icon: Image {
        switch self {
        case .openAI:    Image("openai")
        case .anthropic: Image("anthropic")
        case .mistral:   Image("mistral")
        case .opencode:  Image(systemName: "sparkles")
        case .ollama:    Image("ollama")
        case .custom:    Image(systemName: "slider.horizontal.3")
        }
    }

    /// Whether the icon is a custom asset (as opposed to an SF Symbol).
    /// Custom assets need explicit sizing via `.resizable()` to match SF Symbol scale.
    public var isCustomIcon: Bool {
        switch self {
        case .custom, .opencode: false
        default: true
        }
    }

    /// The asset or SF Symbol name used for the icon.
    public var iconName: String {
        switch self {
        case .openAI:    "openai"
        case .anthropic: "anthropic"
        case .mistral:   "mistral"
        case .opencode:  "sparkles"
        case .ollama:    "ollama"
        case .custom:    "slider.horizontal.3"
        }
    }

    /// The color name used for the icon badge background.
    public var iconColorName: String {
        switch self {
        case .openAI:    "green"
        case .anthropic: "orange"
        case .mistral:   "orange"
        case .opencode:  "cyan"
        case .ollama:    "gray"
        case .custom:    "secondary"
        }
    }

    // MARK: - Connection

    public var platform: ProviderPlatform {
        switch self {
        case .openAI:    .openAIChatCompletions
        case .anthropic: .anthropicMessages
        case .mistral:   .openAIChatCompletions
        case .opencode:  .openAIChatCompletions
        case .ollama:    .ollama
        case .custom:    .openAIChatCompletions
        }
    }

    public var baseURL: String? {
        switch self {
        case .openAI:    "https://api.openai.com/v1"
        case .anthropic: "https://api.anthropic.com/v1"
        case .mistral:   "https://api.mistral.ai/v1"
        case .opencode:  "https://opencode.ai/inference/openai/v1"
        case .ollama:    "http://localhost:11434"
        case .custom:    nil
        }
    }

    /// Custom HTTP headers sent with every request. The OpenCode preset
    /// sends the session header the Console gateway requires for routing
    /// and prompt-cache reuse.
    public var customHeaders: [String: String] {
        switch self {
        case .opencode:
            ["x-opencode-session": ProviderProfile.sessionIDPlaceholder]
        default: [:]
        }
    }

    // MARK: - Model Defaults

    public var defaultModel: String {
        switch self {
        case .openAI:    "gpt-4o"
        case .anthropic: "claude-sonnet-4-20250514"
        case .mistral:   "mistral-large-latest"
        case .opencode:  "kimi-k2.7-code"
        case .ollama:    "llama3.2"
        case .custom:    ""
        }
    }

    public var maxTokens: Int {
        switch self {
        case .anthropic: 40_000
        case .openAI:    16_384
        case .mistral:   8_192
        case .opencode:  16_384
        case .ollama:    4_096
        case .custom:    4_096
        }
    }

    public var contextWindowSize: Int? {
        switch self {
        case .openAI:    128_000
        case .anthropic: 200_000
        case .mistral:   128_000
        case .opencode:  262_144
        default:         nil
        }
    }

    public var reasoningEffort: String? { nil }

    // MARK: - Provider-Specific

    public var cachingEnabled: Bool {
        switch self {
        case .anthropic: true
        default: false
        }
    }

    public var retryMaxAttempts: Int { 3 }
    public var retryBaseDelay: Double { 1.0 }
    public var retryMaxDelay: Double { 30.0 }

    // MARK: - Pricing

    /// The models.dev provider ID used for pricing lookups.
    ///
    /// Returns `nil` for providers where cost estimation doesn't apply
    /// (local inference like Ollama, or fully custom endpoints where we
    /// can't infer the upstream provider).
    public var modelsDevProviderID: String? {
        switch self {
        case .openAI:    "openai"
        case .anthropic: "anthropic"
        case .mistral:   "mistral"
        case .opencode:  "opencode"
        case .ollama:    nil
        case .custom:    nil
        }
    }

    // MARK: - Factory

    /// Create a new `ProviderProfile` by copying all preset values.
    public func makeProfile(sortOrder: Int) -> ProviderProfile {
        ProviderProfile(
            name: self == .custom ? "New Provider" : displayName,
            platform: platform,
            sortOrder: sortOrder,
            baseURL: baseURL,
            customHeaders: customHeaders,
            defaultModel: defaultModel,
            maxTokens: maxTokens,
            contextWindowSize: contextWindowSize,
            reasoningEffort: reasoningEffort,
            cachingEnabled: cachingEnabled,
            retryMaxAttempts: retryMaxAttempts,
            retryBaseDelay: retryBaseDelay,
            retryMaxDelay: retryMaxDelay,
            iconName: iconName,
            iconIsCustom: isCustomIcon,
            iconColorName: iconColorName,
            modelsDevProviderID: modelsDevProviderID
        )
    }
}
