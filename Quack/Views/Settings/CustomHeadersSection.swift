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

/// Edits the custom HTTP headers sent with every request to a provider.
struct CustomHeadersSection: View {
    @Binding var headers: [String: String]
    @State private var newKey = ""
    @State private var newValue = ""

    var body: some View {
        Section {
            ForEach(headers.keys.sorted(), id: \.self) { key in
                HeaderRow(
                    name: key,
                    value: Binding(
                        get: { headers[key] ?? "" },
                        set: { headers[key] = $0 }
                    ),
                    onRemove: { headers.removeValue(forKey: key) }
                )
            }

            HStack {
                TextField("Header", text: $newKey)
                TextField("Value", text: $newValue)
                Button("Add", systemImage: "plus") {
                    let key = newKey.trimmingCharacters(in: .whitespaces)
                    guard !key.isEmpty else { return }
                    headers[key] = newValue
                    newKey = ""
                    newValue = ""
                }
                .disabled(newKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("Custom Headers")
        } footer: {
            Text("Sent with every request to this provider. Use \(ProviderProfile.sessionIDPlaceholder) in a value to send the chat session ID, so servers can track multi-turn sessions.")
        }
    }
}

/// A single custom header row: a read-only name, an editable value, and a
/// remove button. Renaming is delete-and-re-add.
private struct HeaderRow: View {
    let name: String
    @Binding var value: String
    let onRemove: () -> Void

    var body: some View {
        LabeledContent(name) {
            HStack {
                TextField("Value", text: $value)
                    .multilineTextAlignment(.trailing)

                Button("Remove", systemImage: "minus.circle.fill", role: .destructive, action: onRemove)
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
            }
        }
    }
}
