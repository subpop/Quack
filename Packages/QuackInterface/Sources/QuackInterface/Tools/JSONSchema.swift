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

/// A JSON Schema representation for tool parameter validation.
public indirect enum JSONSchema: Sendable, Equatable {
    case string(description: String? = nil, enumValues: [String]? = nil)
    case integer(description: String? = nil)
    case number(description: String? = nil)
    case boolean(description: String? = nil)
    case array(items: JSONSchema, description: String? = nil)
    case object(properties: [String: JSONSchema], required: [String], description: String? = nil)
    case null
    case anyOf([JSONSchema])
    /// A schema carried as-is from an external source (for example an MCP
    /// server), without flattening it into the cases above.
    case raw(JSONValue)
}

public extension JSONSchema {
    /// Wraps this schema in an `anyOf` with `null` to represent an optional value.
    func optional() -> JSONSchema {
        .anyOf([self, .null])
    }

    /// The schema as a JSON value, ready for an `InferenceKit.ToolDefinition`.
    public func encodedJSONValue() throws -> JSONValue {
        let data = try JSONEncoder().encode(self)
        return try JSONValue(parsing: data)
    }
}

extension JSONSchema: Encodable {
    public func encode(to encoder: any Encoder) throws {
        // `.raw` passes the carried value through untouched; it may use any
        // JSON shape, not just the keyed one the other cases emit.
        if case .raw(let value) = self {
            var container = encoder.singleValueContainer()
            try container.encode(value)
            return
        }

        var container = encoder.container(keyedBy: CodingKeys.self)

        switch self {
        case let .string(description, enumValues):
            try container.encode("string", forKey: .type)
            try container.encodeIfPresent(description, forKey: .description)
            try container.encodeIfPresent(enumValues, forKey: .enum)

        case let .integer(description):
            try container.encode("integer", forKey: .type)
            try container.encodeIfPresent(description, forKey: .description)

        case let .number(description):
            try container.encode("number", forKey: .type)
            try container.encodeIfPresent(description, forKey: .description)

        case let .boolean(description):
            try container.encode("boolean", forKey: .type)
            try container.encodeIfPresent(description, forKey: .description)

        case let .array(items, description):
            try container.encode("array", forKey: .type)
            try container.encode(items, forKey: .items)
            try container.encodeIfPresent(description, forKey: .description)

        case let .object(properties, required, description):
            try container.encode("object", forKey: .type)
            try container.encode(properties, forKey: .properties)
            if !required.isEmpty {
                try container.encode(required, forKey: .required)
            }
            try container.encodeIfPresent(description, forKey: .description)
            try container.encode(false, forKey: .additionalProperties)

        case .null:
            try container.encode("null", forKey: .type)

        case let .anyOf(schemas):
            try container.encode(schemas, forKey: .anyOf)

        case .raw:
            fatalError("unreachable — handled above")
        }
    }

    private enum CodingKeys: String, CodingKey {
        case type, description, items, properties, required, anyOf, additionalProperties
        case `enum`
    }
}
