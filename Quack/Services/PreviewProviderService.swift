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

import Observation
import InferenceKit

/// A minimal no-op ``ProviderServiceProtocol`` implementation for SwiftUI previews.
@Observable
@MainActor
final class PreviewProviderService: ProviderServiceProtocol {
    var mlxLoadState: MLXLoadState = .idle

    func resolvedProfile(for session: ChatSession, profiles: [ProviderProfile]) -> ProviderProfile? { nil }
    func resolvedModel(for session: ChatSession, profiles: [ProviderProfile]) -> String { "unknown" }
    func modelConfiguration(id: String, for profile: ProviderProfile?) -> ModelConfiguration { .custom(id) }
    func effectiveContextWindow(for session: ChatSession, profiles: [ProviderProfile]) -> Int? { 128_000 }
    func fallbackProfile(from profiles: [ProviderProfile]) -> ProviderProfile? { nil }
    func invalidateCache() {}
}
