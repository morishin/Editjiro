import SwiftUI

@main
struct EditjiroApp: App {
    @AppStorage("fontSize") var fontSize: Double = 18

    var body: some Scene {
        WindowGroup {
            ContentView()
                .navigationTitle("Editjiro")
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .pasteboard) {
                Button("Copy as Plain Text") {
                    NSApp.sendAction(#selector(MarkdownTextView.copyAsPlainText(_:)), to: nil, from: nil)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
            }
            CommandMenu("Editor") {
                Button("Increase Font Size") {
                    fontSize += 2
                }
                .keyboardShortcut("+", modifiers: .command)
                Button("Decrease Font Size") {
                    fontSize -= 2
                }
                .keyboardShortcut("-", modifiers: .command)
            }
        }
    }
}
