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
import InferenceKitFoundationModels
import InferenceKitMLX
import MLXLMCommon
import QuackInterface

/// Registers the local-engine factories that ``ProviderPlatform/makeEngine``
/// delegates to, so QuackInterface never imports the MLX or FoundationModels
/// frameworks directly. Call ``register()`` once at app startup.
public enum EngineFactories {
    public static func register() {
        ProviderPlatform.mlxEngineFactory = { container, model in
            guard let container = container as? ModelContainer else { return nil }
            return MLXEngine(container: container, model: model)
        }

        ProviderPlatform.foundationModelsEngineFactory = { model in
            FoundationModelsEngine(model: model)
        }
    }
}
