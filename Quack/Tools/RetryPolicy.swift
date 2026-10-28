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

/// Exponential backoff with jitter for retrying transient LLM failures.
public struct RetryPolicy: Sendable, Equatable {
    public let maxAttempts: Int
    public let baseDelay: Duration
    public let maxDelay: Duration

    private static let maxExponentialShift = 10

    public init(
        maxAttempts: Int = 3,
        baseDelay: Duration = .seconds(1),
        maxDelay: Duration = .seconds(30)
    ) {
        precondition(maxAttempts >= 1, "maxAttempts must be at least 1")
        precondition(baseDelay >= .milliseconds(1), "baseDelay must be at least 1ms")
        precondition(maxDelay >= baseDelay, "maxDelay must be at least baseDelay")
        self.maxAttempts = maxAttempts
        self.baseDelay = baseDelay
        self.maxDelay = maxDelay
    }

    /// The delay to wait before the given attempt (1-based), with jitter.
    public func delay(beforeAttempt attempt: Int) -> Duration {
        let shift = min(max(0, attempt - 1), Self.maxExponentialShift)
        let multiplier = 1 << shift
        let exponential = baseDelay * Double(multiplier)
        let capped = min(exponential, maxDelay)
        return capped * Double.random(in: 0.5 ... 1.0)
    }

    static let retryableStatusCodes: Set<Int> = [408, 429, 500, 502, 503, 504]

    public func isRetryable(statusCode: Int) -> Bool {
        Self.retryableStatusCodes.contains(statusCode)
    }
}
