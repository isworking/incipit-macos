import SwiftUI

/// Scaffold for the Incipit library home screen.
///
/// The full build-out (cover grid, sort/filter/search, Play Books-style
/// paginated reader with curl animations, themes, TOC, progress) lives on
/// the `incipit-ffi` UniFFI surface — see the incipit repo's FORMAT.md.
struct LibraryView: View {
    var body: some View {
        NavigationSplitView {
            List {
                Label("All Books", systemImage: "books.vertical")
                Label("Reading", systemImage: "book")
                Label("To Read", systemImage: "bookmark")
            }
            .listStyle(.sidebar)
            .navigationTitle("Incipit")
        } content: {
            Text("Your library will appear here.")
                .foregroundStyle(.secondary)
        } detail: {
            Text("Select a book")
                .foregroundStyle(.secondary)
        }
    }
}
