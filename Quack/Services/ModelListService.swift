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
import InferenceKit

/// Fetches, caches, and provides model lists for each provider profile.
///
/// On first access for a given profile, the service attempts to query the
/// provider's API via `InferenceClient.discoverModels(provider:)`. If the API call
/// succeeds and returns a non-empty list, the result is cached. Otherwise,
/// the service falls back to `ProviderPlatform.knownModels(for:)`.
///
/// The cache is keyed by `ProviderProfile.id` and is invalidated when the
/// profile's configuration changes (e.g., URL or API key).
@Observable
@MainActor
public final class ModelListService: ModelListServiceProtocol {
    // MARK: - Cache Entry

    private struct CacheEntry {
        let models: [String]
        let fetchedAt: Date
    }

    // MARK: - State

    private var cache: [UUID: CacheEntry] = [:]
    private var inFlight: Set<UUID> = []

    // MARK: - Init

    public init() {}

    /// Whether models are currently being fetched for a profile.
    public func isLoading(for profile: ProviderProfile) -> Bool {
        inFlight.contains(profile.id)
    }

    /// Returns the cached or fallback model list for the given profile.
    ///
    /// If models haven't been fetched yet, returns
    /// `ProviderPlatform.knownModels(for:)` as a synchronous fallback.
    /// Call `fetchModels(for:)` to trigger an asynchronous API query.
    public func models(for profile: ProviderProfile) -> [String] {
        if let entry = cache[profile.id] {
            return entry.models
        }
        return profile.platform.knownModels(for: profile)
    }

    /// Fetches models from the provider's API, caching the result.
    ///
    /// If the API returns an empty list or throws, falls back to
    /// `ProviderPlatform.knownModels(for:)`. Safe to call multiple times --
    /// concurrent requests for the same profile are coalesced.
    public func fetchModels(for profile: ProviderProfile) async {
        guard !inFlight.contains(profile.id) else { return }

        inFlight.insert(profile.id)
        defer { inFlight.remove(profile.id) }

        // Local platforms have no list-models endpoint to query;
        // `models(for:)` keeps serving the known-models fallback.
        switch profile.platform {
        case .openAIChatCompletions, .openAIResponses, .anthropicMessages, .geminiGenerateContent, .ollama:
            break
        case .foundationModels, .mlx:
            return
        }

        // Resolve connection details for the discovery call
        let baseURL: URL? = {
            guard let urlString = profile.baseURL else { return nil }
            return URL(string: urlString)
        }()
        let apiKey: String? = profile.platform.requiresAPIKey
            ? KeychainService.load(key: KeychainService.apiKeyKey(for: profile.id))
            : nil

        // Model discovery has no conversation; the profile ID is a stable
        // stand-in for the session placeholder.
        guard let provider = profile.platform.providerConfiguration(
            baseURL: baseURL,
            apiKey: apiKey,
            customHeaders: profile.resolvedCustomHeaders(sessionID: profile.id.uuidString)
        ) else {
            return
        }

        do {
            let fetched = try await InferenceClient.discoverModels(provider: provider)
            if !fetched.isEmpty {
                cache[profile.id] = CacheEntry(
                    models: fetched.map(\.id),
                    fetchedAt: Date()
                )
            }
        } catch {
            // Network failure — keep the known-models fallback
        }
    }

    /// Removes the cached model list for a profile, forcing a re-fetch
    /// on the next call to `fetchModels(for:)`.
    public func invalidate(for profile: ProviderProfile) {
        cache.removeValue(forKey: profile.id)
    }

    /// Removes all cached model lists.
    public func invalidateAll() {
        cache.removeAll()
    }
}
