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

import SwiftUI
import SwiftData

// MARK: - Provider Detail Sheet

struct ProviderDetailSheet: View {
    @Bindable var profile: ProviderProfile

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.providerService) private var providerService
    @State private var apiKey: String = ""
    @State private var showAPIKey: Bool = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        VStack(spacing: 0) {
            sheetHeader
            Divider()
            sheetForm
            Divider()
            sheetFooter
        }
        .frame(width: 500, height: 600)
        .onAppear {
            loadAPIKey()
        }
        .alert(
            "Delete Provider",
            isPresented: $showingDeleteConfirmation
        ) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                deleteProfile()
            }
        } message: {
            Text("Are you sure you want to delete \"\(profile.name)\"? This action cannot be undone.")
        }
    }

    // MARK: - Header

    private var sheetHeader: some View {
        HStack(spacing: 12) {
            providerIcon
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(iconColor.gradient)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(profile.name)
                    .font(.headline)
                Text(profile.platform.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Toggle("", isOn: $profile.isEnabled)
                .onChange(of: profile.isEnabled) {
                    save()
                    providerService.invalidateCache()
                }
                .toggleStyle(.switch)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Form

    private var sheetForm: some View {
        Form {
            // MARK: - Identity
            Section("Provider") {
                TextField("Name", text: $profile.name, prompt: Text("Provider name"))
                    .onChange(of: profile.name) { save() }

                Picker("Protocol", selection: Binding(
                    get: { profile.platform },
                    set: { newValue in
                        profile.platform = newValue
                        profile.baseURL = newValue.defaultBaseURL
                        save()
                        providerService.invalidateCache()
                    }
                )) {
                    ForEach(ProviderPlatform.allCases) { platform in
                        Text(platform.displayName).tag(platform)
                    }
                }
            }

            // MARK: - Connection
            if profile.platform.requiresAPIKey || profile.platform.requiresBaseURL {
                Section("Connection") {
                    if profile.platform.requiresBaseURL {
                        TextField(
                            text: Binding(
                                get: { profile.baseURL ?? "" },
                                set: { profile.baseURL = $0.isEmpty ? nil : $0 }
                            ),
                            prompt: Text("https://api.example.com/v1")
                        ) {
                            Text("URL").font(.body)
                        }
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: profile.baseURL) {
                            save()
                            providerService.invalidateCache()
                        }
                    }

                    if profile.platform.requiresAPIKey {
                        HStack {
                            if showAPIKey {
                                TextField(text: $apiKey, prompt: Text("\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}\u{2022}")) {
                                    Text("API Key")
                                        .font(.body)
                                }
                                .font(.system(.body, design: .monospaced))
                            } else {
                                SecureField(
                                    text: $apiKey,
                                    prompt: Text("sk-01234deadbeef")
                                ) {
                                    Text("API Key")
                                        .font(.body)
                                }
                                .font(.system(.body, design: .monospaced))
                            }

                            Button {
                                showAPIKey.toggle()
                            } label: {
                                Image(systemName: showAPIKey ? "eye.slash" : "eye")
                            }
                            .buttonStyle(.borderless)
                        }
                        .onChange(of: apiKey) {
                            if apiKey.isEmpty {
                                KeychainService.delete(key: KeychainService.apiKeyKey(for: profile.id))
                                apiKey = ""
                                providerService.invalidateCache()
                            } else {
                                saveAPIKey()
                            }
                        }
                    }
                }
            }

            // MARK: - Connection Reliability
            if !profile.platform.isLocal {
                Section("Retries") {
                    LabeledContent(content: {
                        TextField("", value: $profile.retryMaxAttempts, format: .number)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: profile.retryMaxAttempts) { save() }
                    }, label: {
                        Text("Maximum Retry Attempts")
                        Text("Number of times to retry a request after a failure.")
                    })

                    LabeledContent(content: {
                        TextField("", value: $profile.retryBaseDelay, format: .number, prompt: Text("1"))
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: profile.retryBaseDelay) { save() }
                    }, label: {
                        Text("Initial Delay")
                        Text("Number of seconds to wait before sending a request.")
                    })

                    LabeledContent(content: {
                        TextField("", value: $profile.retryMaxDelay, format: .number, prompt: Text("30"))
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: profile.retryMaxDelay) { save() }
                    }, label: {
                        Text("Maximum Delay")
                        Text("Number of seconds to wait for a request to complete before cancelling it.")
                    })
                }
            }

            // MARK: - Custom Headers
            if !profile.platform.isLocal {
                CustomHeadersSection(headers: Binding(
                    get: { profile.customHeaders },
                    set: { newValue in
                        profile.customHeaders = newValue
                        save()
                        providerService.invalidateCache()
                    }
                ))
            }
        }
        .formStyle(.grouped)
        .disabled(!profile.isEnabled)
    }

    // MARK: - Footer

    private var sheetFooter: some View {
        HStack {
            Button("Delete\u{2026}", role: .destructive) {
                showingDeleteConfirmation = true
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            Spacer()
            Button("Done") {
                dismiss()
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    // MARK: - Helpers

    @ViewBuilder
    private var providerIcon: some View {
        if profile.iconIsCustom {
            profile.icon
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 32, height: 32)
        } else {
            profile.icon
                .font(.system(size: 28))
        }
    }

    private var iconColor: Color {
        profile.iconColor
    }

    private func loadAPIKey() {
        apiKey = KeychainService.load(key: KeychainService.apiKeyKey(for: profile.id)) ?? ""
    }

    private func saveAPIKey() {
        guard !apiKey.isEmpty else { return }
        try? KeychainService.save(key: KeychainService.apiKeyKey(for: profile.id), value: apiKey)
        providerService.invalidateCache()
    }

    private func save() {
        try? modelContext.save()
    }

    private func deleteProfile() {
        KeychainService.delete(key: KeychainService.apiKeyKey(for: profile.id))
        modelContext.delete(profile)
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Previews

#Preview("Provider Sheet - OpenAI") {
    let container = PreviewSupport.container
    let data = PreviewSupport.seed(container)

    ProviderDetailSheet(profile: data.profiles[0])
        .previewEnvironment(container: container)
}

#Preview("Provider Sheet - Anthropic") {
    let container = PreviewSupport.container
    let data = PreviewSupport.seed(container)

    ProviderDetailSheet(profile: data.profiles[1])
        .previewEnvironment(container: container)
}
#Preview("Provider Sheet - Google AI") {
    let container = PreviewSupport.container
    let data = PreviewSupport.seed(container)

    ProviderDetailSheet(profile: data.profiles[4])
        .previewEnvironment(container: container)
}


