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
import InferenceKit

/// Picker for the reasoning-effort setting, offering only the rungs the
/// resolved model supports.
///
/// "Default" (nil, the provider default) is always offered. "None" appears
/// only for models that can turn reasoning off. Budget-era models cap the
/// ladder at "Extra High". Unknown capabilities offer the full ladder.
struct ReasoningEffortPicker: View {
    @Binding var effort: String?
    let capability: ThinkingCapability?

    var body: some View {
        Picker("", selection: $effort) {
            Text("Default").tag(nil as String?)
            Divider()
            ForEach(rungs, id: \.self) { rung in
                Text(Self.label(for: rung)).tag(rung.rawValue as String?)
            }
        }
        .labelsHidden()
    }

    /// The rungs to offer, in ladder order.
    private var rungs: [ThinkingConfiguration.Effort] {
        let ladder = ThinkingConfiguration.Effort.allCases
        var offered: [ThinkingConfiguration.Effort]
        if let supported = capability?.supportedEfforts, !supported.isEmpty {
            offered = ladder.filter { supported.contains($0) }
        } else if capability?.budgetRange != nil {
            // Budget-era models have no mapping above "Extra High".
            offered = ladder.filter { $0 != .max }
        } else {
            offered = ladder
        }
        if capability?.alwaysOn == true {
            offered.removeAll { $0 == .none }
        }
        return offered
    }

    /// Display label for an effort rung.
    static func label(for rung: ThinkingConfiguration.Effort) -> String {
        switch rung {
        case .none: "None"
        case .minimal: "Minimal"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .xhigh: "Extra High"
        case .max: "Maximum"
        }
    }
}

/// The reasoning row for model-parameter forms: a capability-driven effort
/// picker with a token-budget footnote for budget-era models.
struct ReasoningEffortRow: View {
    @Binding var effort: String?
    let capability: ThinkingCapability?

    var body: some View {
        LabeledContent {
            ReasoningEffortPicker(effort: $effort, capability: capability)
        } label: {
            Text("Reasoning")
            Text("Thinking depth for capable models.")
            if let footnote {
                Text(footnote)
            }
        }
    }

    /// For budget-era models, the token budget the selected rung maps to.
    private var footnote: String? {
        guard let budget = ProviderService.thinkingBudget(forEffort: effort, capability: capability),
              let rung = effort.flatMap(ThinkingConfiguration.Effort.init(rawValue:))
        else { return nil }
        return "\(ReasoningEffortPicker.label(for: rung)) ≈ \(budget.formatted()) thinking tokens"
    }

    /// Footnote for max-output-token fields when budget-era thinking will
    /// consume part of the output limit, growing the effective maximum.
    static func maxTokensFootnote(effort: String?, capability: ThinkingCapability?) -> String? {
        ProviderService.thinkingBudget(forEffort: effort, capability: capability) != nil
            ? "Grows to make room for thinking tokens." : nil
    }
}

#Preview("Reasoning Effort") {
    Form {
        ReasoningEffortRow(
            effort: .constant("high"),
            capability: ThinkingCapability(supportedEfforts: [.low, .medium, .high])
        )
        ReasoningEffortRow(
            effort: .constant("high"),
            capability: ThinkingCapability(budgetRange: 1_024...64_000)
        )
        ReasoningEffortRow(
            effort: .constant(nil),
            capability: nil
        )
        ReasoningEffortRow(
            effort: .constant("medium"),
            capability: ThinkingCapability(supportedEfforts: [.low, .medium, .high, .xhigh, .max], alwaysOn: true)
        )
    }
    .formStyle(.grouped)
    .frame(width: 340)
}
