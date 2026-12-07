import SwiftUI

@main
struct IncipitApp: App {
    @StateObject private var store = LibraryStore()
    @StateObject private var locations = LocationStore()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environmentObject(store)
                .environmentObject(locations)
                .frame(minWidth: 960, minHeight: 640)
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
