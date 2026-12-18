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

struct InspectorSkillsTab: View {
    @Bindable var session: ChatSession

    @Environment(\.modelContext) private var modelContext
    @Environment(\.skillService) private var skillService

    var body: some View {
        Form {
            Section {
                let discovered = skillService.discoveredSkills
                if discovered.isEmpty {
                    Text("No skills available.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(discovered) { skill in
                        Toggle(skill.name, isOn: alwaysEnabledSkillBinding(for: skill.name))
                    }
                }
            } header: {
                Text("Always-Enabled Skills")
                Text("These skills are loaded into the prompt for this chat. Other skills remain available on demand.")
            }
        }
        .formStyle(.grouped)
        .controlSize(.small)
        .font(.subheadline)
    }

    private func alwaysEnabledSkillBinding(for skillName: String) -> Binding<Bool> {
        Binding(
            get: { session.alwaysEnabledSkillNames?.contains(skillName) ?? false },
            set: { isEnabled in
                var names = session.alwaysEnabledSkillNames ?? []
                if isEnabled {
                    if !names.contains(skillName) { names.append(skillName) }
                } else {
                    names.removeAll { $0 == skillName }
                }
                session.alwaysEnabledSkillNames = names.isEmpty ? nil : names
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

    InspectorSkillsTab(session: data.session)
        .previewEnvironment(container: container)
        .frame(width: 320, height: 400)
}
