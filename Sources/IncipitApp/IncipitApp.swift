import SwiftUI

@main
struct IncipitApp: App {
    @StateObject private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(store)
                .frame(minWidth: 900, minHeight: 620)
        }
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            CommandGroup(after: .newItem) {
                Button("Reload Library") { store.reload() }
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }
}
