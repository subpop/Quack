// Copyright 2026 Link Dupont
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

import SwiftUI
import SwiftData
import InferenceKit

/// Displays advanced sampling, tool-use, and context management settings.
struct InspectorAdvancedTab: View {
    @Bindable var session: ChatSession

    @Environment(\.modelContext) private var modelContext
    @Environment(\.providerService) private var providerService
    @Query(sort: \ProviderProfile.sortOrder) private var profiles: [ProviderProfile]

    var body: some View {
        Form {
            if resolvedModelConfiguration.supportsTemperature != false {
                Section("Sampling") {
                    LabeledContent {
                        Slider(value: temperatureBinding, in: 0...2, step: 0.1)
                        if session.temperature != nil {
                            Button("Use Provider Setting", systemImage: "arrow.counterclockwise") {
                                session.temperature = nil
                                save()
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                        }
                    } label: {
                        Text("Temperature")
                        Text("Controls randomness of responses.")
                    }
                }
            }

            Section("Tool Use") {
                LabeledContent {
                    TextField("", value: $session.maxToolRounds, format: .number, prompt: Text("10"))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                        .onChange(of: session.maxToolRounds) { save() }
                } label: {
                    Text("Max Tool Rounds")
                    Text("Tool-calling iterations per response.")
                }
            }

            contextSection
        }
        .formStyle(.grouped)
        .controlSize(.small)
        .font(.subheadline)
    }

    // MARK: - Context Management Section

    private var contextSection: some View {
        Section("Context Management") {
            LabeledContent(content: {
                TextField(
                    "",
                    value: $session.contextWindowTokens,
                    format: .number,
                    prompt: Text("auto")
                )
                .textFieldStyle(.roundedBorder)
                .frame(width: 100)
                .onChange(of: session.contextWindowTokens) { save() }
            }, label: {
                Text("Context Window")
                Text(effectiveContextDescription)
            })

            LabeledContent(content: {
                Slider(
                    value: compactionBinding,
                    in: 0.3...0.95,
                    step: 0.05
                )
                if session.compactionThreshold != nil {
                    Button("Use Automatic Threshold", systemImage: "arrow.counterclockwise") {
                        session.compactionThreshold = nil
                        save()
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }, label: {
                Text("Compaction Threshold")
                Text(thresholdDescription)
            })
            .disabled(effectiveContext == nil)

            LabeledContent(content: {
                TextField(
                    "",
                    value: $session.maxMessages,
                    format: .number
                )
                .textFieldStyle(.roundedBorder)
                .frame(width: 100)
                .onChange(of: session.maxMessages) { save() }
            }, label: {
                Text("Maximum Messages")
                Text("Limit messages sent to the model.")
            })
        }
    }

    // MARK: - Context Helpers

    /// The effective context window: the session override or the resolved
    /// model's catalog limit. Nil when both are unknown.
    private var effectiveContext: Int? {
        providerService.effectiveContextWindow(for: session, profiles: profiles)
    }

    private var resolvedModelConfiguration: InferenceKit.ModelConfiguration {
        let profile = providerService.resolvedProfile(for: session, profiles: profiles)
        let modelID = providerService.resolvedModel(for: session, profiles: profiles)
        return providerService.modelConfiguration(id: modelID, for: profile)
    }

    private var effectiveContextDescription: String {
        if let context = effectiveContext {
            let source = (session.contextWindowTokens ?? 0) > 0 ? "session override" : "model limit"
            return "\(context.formatted()) tokens · \(source)"
        }
        return "Unknown — set a value to enable compaction."
    }

    private var thresholdDescription: String {
        guard let context = effectiveContext else {
            return "When to summarize context."
        }
        let limit = Int(Double(context) * (session.compactionThreshold ?? 0.7))
        return "Summarizes when the conversation exceeds about \(limit.formatted()) tokens."
    }

    // MARK: - Bindings

    private var temperatureBinding: Binding<Double> {
        Binding(
            get: { session.temperature ?? 1.0 },
            set: { session.temperature = $0; save() }
        )
    }

    private var compactionBinding: Binding<Double> {
        Binding(
            get: { session.compactionThreshold ?? 0.7 },
            set: { newValue in
                session.compactionThreshold = newValue
                save()
            }
        )
    }

    private func save() {
        try? modelContext.save()
    }
}

#Preview {
    let container = PreviewSupport.container
    let data = PreviewSupport.seed(container)

    InspectorAdvancedTab(session: data.session)
        .previewEnvironment(container: container)
        .frame(width: 320, height: 400)
}
