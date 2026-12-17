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
    @State private var draftHeaders: [HeaderDraft]
    @FocusState private var focusedField: Field?

    private struct HeaderDraft: Identifiable {
        let id = UUID()
        var key: String = ""
        var value: String = ""
        var savedKey: String?
    }

    private enum Field: Hashable {
        case key(UUID)
        case value(UUID)

        var id: UUID {
            switch self {
            case .key(let id), .value(let id): id
            }
        }
    }

    init(headers: Binding<[String: String]>) {
        _headers = headers
        _draftHeaders = State(initialValue: headers.wrappedValue.keys.sorted().map { key in
            HeaderDraft(key: key, value: headers.wrappedValue[key] ?? "", savedKey: key)
        })
    }

    var body: some View {
        Section {
            ForEach($draftHeaders) { $header in
                HStack {
                    TextField("", text: $header.key, prompt: Text("NAME"))
                        .focused($focusedField, equals: .key(header.id))
                        .frame(maxWidth: .infinity)
                    Text("=")
                        .foregroundStyle(.secondary)
                    TextField("", text: $header.value, prompt: Text("VALUE"))
                        .focused($focusedField, equals: .value(header.id))
                        .frame(maxWidth: .infinity)

                    Button("Remove", systemImage: "minus.circle.fill", role: .destructive) {
                        if let savedKey = header.savedKey {
                            headers.removeValue(forKey: savedKey)
                        }
                        draftHeaders.removeAll { $0.id == header.id }
                    }
                    .buttonStyle(.borderless)
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.red)
                }
                .font(.system(.body, design: .monospaced))
            }

            Button("Add Header", systemImage: "plus") {
                draftHeaders.append(HeaderDraft())
            }
            .buttonStyle(.borderless)
        } header: {
            Text("Custom Headers")
        } footer: {
            Text("Sent with every request to this provider. Use \(ProviderProfile.sessionIDPlaceholder) in a value to send the chat session ID, so servers can track multi-turn sessions.")
        }
        .onChange(of: focusedField) { oldValue, newValue in
            if let oldValue, oldValue != newValue {
                saveHeader(id: oldValue.id)
            }
        }
        .onDisappear {
            for id in draftHeaders.map(\.id) {
                saveHeader(id: id)
            }
        }
    }

    private func saveHeader(id: UUID) {
        guard let index = draftHeaders.firstIndex(where: { $0.id == id }) else { return }
        let key = draftHeaders[index].key.trimmingCharacters(in: .whitespaces)
        let value = draftHeaders[index].value
        guard !key.isEmpty, !value.trimmingCharacters(in: .whitespaces).isEmpty else { return }

        if let savedKey = draftHeaders[index].savedKey, savedKey != key {
            headers.removeValue(forKey: savedKey)
        }
        headers[key] = value
        draftHeaders[index].savedKey = key
        draftHeaders.removeAll { $0.id != id && $0.savedKey == key }
    }
}

#Preview("Custom Headers") {
    @Previewable @State var headers = [
        "X-Client": "Quack",
        "X-Session-ID": ProviderProfile.sessionIDPlaceholder
    ]

    Form {
        CustomHeadersSection(headers: $headers)
    }
    .formStyle(.grouped)
    .frame(width: 500, height: 400)
}
