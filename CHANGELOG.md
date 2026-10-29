## Unreleased

- 🔁 Replaced AgentRunKit with InferenceKit (LLM inference) and MCPKit (MCP
  transport) as local sibling packages
- 🏗️ Collapsed the QuackKit framework and QuackInterface package into the
  app target; Quack is now a single module with no embedded framework
- 💥 Removed the Vertex AI (Claude) platform; stored profiles are deleted on
  first launch. Use first-party Anthropic instead
- 🔌 Provider types are now wire protocols: OpenAI Chat Completions, OpenAI
  Responses, Anthropic Messages, Gemini generateContent, and Ollama's native
  API, alongside Apple Intelligence and MLX
- 💥 Removed the Vertex AI (Gemini) provider; provider profiles are reset on
  first launch and the built-in Apple Intelligence profile is restored
- 🔗 Providers can define custom HTTP headers, sent with every request;
  use `{sessionID}` in a value to send the chat session ID, so gateways can
  track multi-turn conversations
- 🔌 Added the OpenCode provider preset, which sends the
  `x-opencode-session` header the OpenCode Console gateway requires
- 💥 Removed the Together provider preset
- ✂️ Presets are now quick-fill templates over plain custom providers —
  OpenAI, Anthropic, Mistral, OpenCode, Ollama, and a blank Custom tile;
  the Google Gemini, OpenRouter, and Groq presets are removed (Gemini
  remains available by configuring the generateContent protocol by hand)
- 🔑 A provider's API-key requirement is now derived from its wire
  protocol instead of a stored flag, so it always matches the selected
  protocol; schema V12 migrates stored profiles in place, preserving
  keys, headers, and settings
- 🧠 Reasoning effort now maps to each model's supported thinking
  configuration (effort levels or token budgets)
- 🧠 Reasoning pickers offer only the effort levels each model supports,
  with a "None" option only where reasoning can be turned off; thinking
  controls are hidden for on-device providers
- 🌡️ Temperature controls are hidden for reasoning-only models that
  reject them (OpenAI o-series, GPT-5 and later)
- 📝 Reasoning and max-token fields show the thinking-token budget each
  effort level maps to for budget-era models
- 🧠 Context windows now come from the bundled model catalog instead of a
  stored per-provider field; models not in the catalog have no context
  window until one is set per-session, and automatic compaction stays off
  for those sessions
- 🎛️ The inspector's Context tab shows the effective context window and
  offers a per-session override, and the compaction threshold is disabled
  when the window is unknown
- 💥 Model options moved off the provider: maximum tokens and reasoning
  effort live on the persona (stamped into new sessions) and the session
  inspector, not the provider sheet; schema V13 adds the session context
  override and V14 drops the provider columns, migrating profiles in place
- ⚙️ Max output tokens now resolve from the session value, the model's
  catalog limit, or the protocol default
- 📦 Ollama requests now pass the effective context window as `num_ctx`,
  and MLX bounds its KV cache by the same value
- 🔌 The on-device Apple Intelligence model now appears in model pickers
  as "on-device" and reports its 4,096-token context and output limits
- 🐛 Fix the provider sheet's Base Delay placeholder showing 30 instead
  of the actual default of 1 second
- 🔄 Model-list fallbacks now come from the bundled model catalog instead
  of hardcoded model ids
- ⏳ Provider retries now happen per round, before any response text is
  emitted, so retried requests never duplicate output
- 📂 MLX models download to the HuggingFace Hub cache layout
  (`~/.cache/huggingface/hub`); models downloaded by earlier versions need
  re-downloading

## 0.2.3 (8) (2026-06-11)

- 🧠 Context window management with automatic compaction for long-running sessions
- 🖼️ Image and PDF attachments with multimodal support (paste, drag & drop, file picker)
- 🔧 Built-in Git tools (status, diff, log, commit) replacing shell-based Git workflows
- 💬 Auto-generated session summaries in the sidebar
- ✨ Streaming text chunks fade in smoothly with content transitions
- 🤖 On-device Foundation Model summarization for tool call results
- 🔨 Refactored tool call lifecycle with inline permission prompts
- ⬆️ AgentRunKit updated to 4.3.0
- 🐛 Fix notifications not being sent due to missing protocol conformance
- 🐛 Fix previews crashing by using an in-memory ModelContainer

## 0.2.2 (7) (2026-04-27)

- 🐛 Fixed an issue running multiple MCP servers simultaneously

## 0.2.1 (6) (2026-04-24)

- 💥 Fixed an issue migrating from the SwiftData schema in 0.1.3

### Additional changes from 0.2.0

- 🧩 Skills support for loading specialized instruction sets
- 🤖 Default coding assistant with provider-specific system prompts and dynamic AGENTS.md injection
- 📂 Per-session working directories with folder picker (Cmd+Shift+N) so tools operate relative to a project
- 🌐 Environment context (`<env>` block) injected into prompts with working directory and platform info
- 🎨 Redesigned inspector with tab-based layout
- 💬 Improved chat session UX in inspector and new chat sheet
- ⚙️ General Settings with appearance option
- 💡 Response indicator replaces initial "Thinking" spinner
- ⬆️ AgentRunKit updated to 2.0.x
- 📊 os_signpost instrumentation for streaming markdown renderer profiling
- 🚨 MCP server error messages now surfaced to the user
- 🐛 Fix WebSearch tool not registering due to secret injection ordering
- 🐛 Fix MainView preview crash caused by customizable toolbar

## 0.2.0 (5) (2026-04-24)

- 🧩 Skills support for loading specialized instruction sets
- 🤖 Default coding assistant with provider-specific system prompts and dynamic AGENTS.md injection
- 📂 Per-session working directories with folder picker (Cmd+Shift+N) so tools operate relative to a project
- 🌐 Environment context (`<env>` block) injected into prompts with working directory and platform info
- 🎨 Redesigned inspector with tab-based layout
- 💬 Improved chat session UX in inspector and new chat sheet
- ⚙️ General Settings with appearance option
- 💡 Response indicator replaces initial "Thinking" spinner
- ⬆️ AgentRunKit updated to 2.0.x
- 📊 os_signpost instrumentation for streaming markdown renderer profiling
- 🚨 MCP server error messages now surfaced to the user
- 🐛 Fix WebSearch tool not registering due to secret injection ordering
- 🐛 Fix MainView preview crash caused by customizable toolbar

## 0.1.3 (4) (2026-04-16)

- 🧠 MLX provider with on-device model management and HuggingFace model browser
- 🤖 System prompt generation using on-device Foundation Model
- 🎨 Animated infographic in inspector session info section
- 🐛 Various bug fixes and improvements

## 0.1.2 (3) (2026-04-10)

- 🛠️ Built-in tools system with dedicated settings view
- 📊 Session statistics with token usage tracking
- 📈 Token stats bar displayed above the compose view
- 📋 Proper Markdown table rendering with SwiftUI Grid layout
- 🤖 Assistant avatars shown in sidebar session rows
- 🏗️ Moved DEVELOPMENT_TEAM to Secrets.xcconfig for cleaner project config
- 🎨 UI polish (increased compose field corner radius)
- 🐛 Fix Sparkle feed URL, internal streaming event refactor

## 0.1.1 (2) (2026-03-28)

- 📝 Export chat session transcripts
- 💬 Auto-generated chat session titles
- 🔔 User Notifications for tool call permission prompts
- 🔧 Persistent tool permissions and configurable max tool call rounds
- ✨ Improved tool call result display and message history
- 🎨 UI polish (rounded glass effect, layout tweaks)
- 🐛 Minor bug fixes and improvements

## 0.1.0 (1) (2026-03-27)

- 🎁 Initial app release
