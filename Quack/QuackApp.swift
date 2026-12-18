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
import os

@main
struct QuackApp: App {
    @StateObject private var updater = SoftwareUpdater()

    @AppStorage("appearanceMode") private var appearanceMode: AppAppearance = .system

    @State private var providerService = ProviderService()
    @State private var chatService = ChatService()
    @State private var mcpService = MCPService()
    @State private var builtInToolService: BuiltInToolService
    @State private var modelListService = ModelListService()
    @State private var notificationService = NotificationService()
    @State private var modelPricingService = ModelPricingService()
    @State private var skillService = SkillService()
    @State private var mlxModelService: MLXModelService
    @State private var mlxModelServiceBox: MLXModelServiceBox

    @Environment(\.openWindow) private var openWindow

    private static let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"
    private static let isRunningTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    init() {
        let service = MLXModelService()
        _mlxModelService = State(initialValue: service)
        _mlxModelServiceBox = State(initialValue: MLXModelServiceBox(service: service))

        guard !Self.isPreview, !Self.isRunningTests else {
            _builtInToolService = State(initialValue: BuiltInToolService())
            return
        }

        // Inject build-time secrets into the framework — must happen before
        // BuiltInToolService is created so it can see the Tavily key.
        let tavilyKey = Secrets.tavilyAPIKey
        SecretsProvider.tavilyAPIKey = tavilyKey
        BuiltInTool.webSearchAPIKey = tavilyKey
        _builtInToolService = State(initialValue: BuiltInToolService())

        // Register the local-engine factories so ProviderPlatform can
        // construct MLX and Foundation Models engines without importing
        // those frameworks.
        EngineFactories.register()
    }

    var sharedModelContainer: SwiftData.ModelContainer = {
        if isPreview || isRunningTests {
            do {
                let config = ModelConfiguration(isStoredInMemoryOnly: true)
                return try ModelContainer(
                    for: ChatSession.self, ChatMessageRecord.self,
                         ProviderProfile.self, MCPServerConfig.self,
                         Assistant.self, AgentSkill.self,
                    configurations: config
                )
            } catch {
                fatalError("Cannot create preview ModelContainer: \(error)")
            }
        }

        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!

        #if DEBUG
        let storeURL = appSupport
            .appendingPathComponent("app.subpop.Quack")
            .appendingPathComponent("QuackDebug.store")
        #else
        let storeURL = appSupport
            .appendingPathComponent("app.subpop.Quack")
            .appendingPathComponent("Quack.store")
        #endif

        try? FileManager.default.createDirectory(
            at: storeURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let config = ModelConfiguration(url: storeURL)

        do {
            return try ModelContainer(
                for: ChatSession.self, ChatMessageRecord.self,
                     ProviderProfile.self, MCPServerConfig.self,
                     Assistant.self, AgentSkill.self,
                migrationPlan: QuackMigrationPlan.self,
                configurations: config
            )
        } catch {
            Logger.database.error(
                "Failed to create persistent ModelContainer, falling back to in-memory store: \(error)"
            )
            do {
                let fallbackConfig = ModelConfiguration(isStoredInMemoryOnly: true)
                return try ModelContainer(
                    for: ChatSession.self, ChatMessageRecord.self,
                         ProviderProfile.self, MCPServerConfig.self,
                         Assistant.self, AgentSkill.self,
                    configurations: fallbackConfig
                )
            } catch {
                fatalError("Cannot create even an in-memory ModelContainer: \(error)")
            }
        }
    }()

    var body: some Scene {
        WindowGroup(id: "main") {
            MainView()
                .preferredColorScheme(appearanceMode.colorScheme)
                .environment(\.providerService, providerService)
                .environment(\.chatService, chatService)
                .environment(\.mcpService, mcpService)
                .environment(\.builtInToolService, builtInToolService)
                .environment(\.skillService, skillService)
                .environment(\.modelListService, modelListService)
                .environment(modelPricingService)
                .environment(\.mlxModelServiceBox, mlxModelServiceBox)
                .task {
                    guard !Self.isPreview, !Self.isRunningTests else { return }

                    chatService.notificationService = notificationService
                    chatService.skillService = skillService
                    chatService.titleGenerator = { message in
                        await TextGenerationService.generateTitle(for: message)
                    }
                    chatService.summaryGenerator = { message in
                        await TextGenerationService.generateSummary(for: message)
                    }
                    chatService.toolCallSummaryGenerator = { name, arguments, result in
                        await TextGenerationService.generateToolCallSummary(
                            name: name, arguments: arguments, result: result
                        )
                    }
                    chatService.conversationSummaryGenerator = { messages in
                        await TextGenerationService.generateConversationSummary(
                            messages: messages
                        )
                    }
                    notificationService.requestAuthorization()
                    providerService.mlxModelService = mlxModelService

                    // Set up the skill service singleton and scan for skills
                    SkillService.shared = skillService
                    skillService.reloadSkills(
                        modelContext: sharedModelContainer.mainContext
                    )
                    skillService.scanForSkills()
                }
        }
        .modelContainer(sharedModelContainer)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    updater.checkForUpdates()
                }
                .disabled(!updater.canCheckForUpdates)
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy Last Response") {
                    NotificationCenter.default.post(name: .copyLastResponse, object: nil)
                }
            }
            CommandMenu("Conversation") {
                Button("Regenerate Last Response") {
                    NotificationCenter.default.post(name: .regenerateLastResponse, object: nil)
                }

                Button("Compact Conversation") {
                    NotificationCenter.default.post(name: .compactConversation, object: nil)
                }
            }
            CommandGroup(replacing: .newItem) {
                Button("New Chat") {
                    NotificationCenter.default.post(name: .newChat, object: nil)
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Chat with Options\u{2026}") {
                    NotificationCenter.default.post(name: .newChatWithOptions, object: nil)
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Divider()

                Button("Export Transcript…") {
                    NotificationCenter.default.post(name: .exportTranscript, object: nil)
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }
            SidebarCommands()
            CommandGroup(after: .singleWindowList) {
                Button("Quack", systemImage: "macwindow") {
                    if let window = NSApplication.shared.windows.first(where: { $0.canBecomeMain }) {
                        window.deminiaturize(nil)
                        window.makeKeyAndOrderFront(nil)
                        NSApplication.shared.activate()
                    } else {
                        openWindow(id: "main")
                    }
                }
                .keyboardShortcut("0")
            }
        }

        Settings {
            SettingsView(updater: updater)
                .preferredColorScheme(appearanceMode.colorScheme)
                .environment(\.providerService, providerService)
                .environment(\.chatService, chatService)
                .environment(\.mcpService, mcpService)
                .environment(\.builtInToolService, builtInToolService)
                .environment(\.skillService, skillService)
                .environment(\.modelListService, modelListService)
                .environment(modelPricingService)
                .environment(\.mlxModelServiceBox, mlxModelServiceBox)
                .modelContainer(sharedModelContainer)
        }
    }
}

extension Notification.Name {
    static let newChat = Notification.Name("newChat")
    static let newChatWithOptions = Notification.Name("newChatWithOptions")
    static let copyLastResponse = Notification.Name("copyLastResponse")
    static let regenerateLastResponse = Notification.Name("regenerateLastResponse")
    static let compactConversation = Notification.Name("compactConversation")
    static let exportTranscript = Notification.Name("exportTranscript")
}

extension Logger {
    static let database = Logger(subsystem: "com.quack.app", category: "database")
}
