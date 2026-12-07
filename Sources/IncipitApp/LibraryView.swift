import SwiftUI
import IncipitFFI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var locations: LocationStore

    @State private var selection: BookSummaryRecord?
    @State private var importing = false
    @State private var showExtensions = false
    @State private var showLocations = false
    @State private var showAddStorage = false
    @State private var showMetadata = false
    @State private var sortKey = "title"

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 24)]

    private var sortedBooks: [BookSummaryRecord] {
        store.books.sorted { left, right in
            switch sortKey {
            case "author":
                return (left.authors.first ?? "") < (right.authors.first ?? "")
            case "added":
                return left.addedAt > right.addedAt
            case "series":
                return (left.series ?? "~") < (right.series ?? "~")
            default:
                return left.sortTitle < right.sortTitle
            }
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detail
        }
        .searchable(text: $store.query, placement: .sidebar, prompt: "Search books and text")
        .onChange(of: store.query) { _, _ in store.reload() }
        .toolbar {
            ToolbarItemGroup {
                Menu {
                    Button("New Library…") { newLibrary() }
                    Button("Add Storage Location…") { showAddStorage = true }
                    Button("Manage Locations…") { showLocations = true }
                    Divider()
                    Button("Import EPUB…") { importing = true }
                    Button("Edit Metadata…") { showMetadata = true }
                        .disabled(selection == nil)
                } label: {
                    Label("Library", systemImage: "books.vertical")
                }

                Button {
                    importing = true
                } label: {
                    Label("Import", systemImage: "plus")
                }
                .help("Import EPUB files")

                Button {
                    showExtensions = true
                } label: {
                    Label("Storage", systemImage: "externaldrive")
                }
                .help("Storage locations and extensions")
            }
        }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [UTType(filenameExtension: "epub") ?? .data],
            allowsMultipleSelection: true
        ) { result in
            if case let .success(urls) = result {
                store.importEpubs(urls)
            }
        }
        .sheet(isPresented: $showExtensions) {
            ExtensionsView()
                .environmentObject(store)
        }
        .sheet(isPresented: $showLocations) {
            LocationsView()
                .environmentObject(store)
                .environmentObject(locations)
        }
        .sheet(isPresented: $showAddStorage) {
            AddStorageView()
                .environmentObject(store)
                .environmentObject(locations)
        }
        .sheet(isPresented: $showMetadata) {
            if let book = selection {
                MetadataEditor(book: book)
                    .environmentObject(store)
            }
        }
        .task {
            if store.library == nil {
                if let location = locations.active {
                    store.openLocation(location)
                } else {
                    store.open()
                }

                if let first = store.books.first {
                    selection = first
                }
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section("Books") {
                ForEach(sortedBooks, id: \.id) { book in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(book.title).lineLimit(1)
                        Text(book.authors.joined(separator: ", "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .tag(book)
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
        .safeAreaInset(edge: .bottom) {
            Text(store.status)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let book = selection,
           let volume = store.volume(bookId: book.id) {
            ReaderView(book: book, volume: volume)
                .id(book.id)
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 24) {
                    ForEach(sortedBooks, id: \.id) { book in
                        BookCard(book: book, cover: store.covers[book.id])
                            .onTapGesture { selection = book }
                            .contextMenu {
                                Button("Export EPUB") { store.export(book) }
                                Menu("Status") {
                                    Button("Unread") { store.setStatus("unread", for: book.id) }
                                    Button("Reading") { store.setStatus("reading", for: book.id) }
                                    Button("Finished") { store.setStatus("finished", for: book.id) }
                                    Divider()
                                    Button("Clear") { store.setStatus(nil, for: book.id) }
                                }
                            }
                    }
                }
                .padding(24)

                if store.books.isEmpty {
                    ContentUnavailableView(
                        "No books yet",
                        systemImage: "books.vertical",
                        description: Text("Import an EPUB to get started.")
                    )
                    .padding(.top, 80)
                }
            }
            .background(Color(white: 0.97))
            .safeAreaInset(edge: .top) {
                HStack(spacing: 12) {
                    Text(selection?.title ?? "All books")
                        .font(.title2.weight(.semibold))

                    Spacer()

                    Picker("Sort", selection: $sortKey) {
                        Text("Title").tag("title")
                        Text("Author").tag("author")
                        Text("Added").tag("added")
                        Text("Series").tag("series")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 300)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(.regularMaterial)
            }
        }
    }

    private func newLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Create library"
        panel.message = "Choose a folder for the new library."

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let location = LibraryLocation(
            name: url.lastPathComponent,
            uri: "fs://",
            configJson: "{\"path\":\"\(url.path)\"}"
        )

        store.openLocation(location)
        locations.add(location)
    }
}

private struct BookCard: View {
    let book: BookSummaryRecord
    let cover: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(white: 0.88))

                if let cover {
                    Image(nsImage: cover)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                } else {
                    Image(systemName: "book.closed")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                }
            }
            .aspectRatio(0.68, contentMode: .fit)
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)

            Text(book.title)
                .font(.callout.weight(.medium))
                .lineLimit(2)

            Text(book.authors.isEmpty ? "Unknown author" : book.authors.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if let series = book.series {
                Text(series)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
    }
}

struct ExtensionsView: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var installing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Storage and extensions").font(.title3.weight(.semibold))
                Spacer()
                Button("Done") { dismiss() }
            }

            Text("Mountable schemes: \(store.schemes.joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(.secondary)

            List(store.extensions, id: \.id) { ext in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ext.name).font(.callout.weight(.medium))
                        Text(ext.version).font(.caption2).foregroundStyle(.secondary)

                        if ext.builtin {
                            Text("built in")
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .background(.quaternary, in: Capsule())
                        }

                        if !ext.signature.isEmpty && ext.signature != "unsigned" {
                            Label(ext.signature, systemImage: "checkmark.seal")
                                .font(.caption2)
                                .foregroundStyle(.green)
                        }
                    }

                    if !ext.description.isEmpty {
                        Text(ext.description).font(.caption).foregroundStyle(.secondary)
                    }

                    Text(ext.schemes.joined(separator: ", ")).font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 2)
            }

            HStack {
                Button("Install extension bundle…") { installing = true }
                Spacer()
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
        .fileImporter(
            isPresented: $installing,
            allowedContentTypes: [UTType(filenameExtension: "zip") ?? .archive],
            allowsMultipleSelection: false
        ) { result in
            if case let .success(urls) = result, let url = urls.first {
                _ = try? store.library?.installExtension(zipPath: url.path)
                store.loadExtensions()
            }
        }
    }
}
