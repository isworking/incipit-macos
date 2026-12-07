import SwiftUI

@main
struct IncipitApp: App {
    var body: some Scene {
        WindowGroup {
            LibraryView()
                .frame(minWidth: 960, minHeight: 600)
        }
        .windowToolbarStyle(.unified)
    }
}
