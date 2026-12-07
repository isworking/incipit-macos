import SwiftUI
import IncipitFFI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var locations: LocationStore
    @EnvironmentObject private var themes: ThemeStore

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
                    Picker("Theme", selection: Binding(
                        get: { themes.active.id },
                        set: { id in
                            if let palette = themes.palettes.first(where: { $0.id == id }) {
                                themes.select(palette)
                            }
                        }
                    )) {
                        ForEach(themes.palettes) { palette in
                            Text(palette.name).tag(palette.id)
                        }
                    }

                    Picker("Appearance", selection: $themes.appearanceOverride) {
                        Text("System").tag("system")
                        Text("Light").tag("light")
                        Text("Dark").tag("dark")
                    }

                    Divider()

                    Button("Import Theme…") { importTheme() }
                    Button("Export Current Theme…") { themes.export(themes.active) }

                    Divider()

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
        .scrollContentBackground(.hidden)
        .background(themes.active.background)
        .foregroundStyle(themes.active.text)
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
            .background(themes.active.background)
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
                .foregroundStyle(themes.active.text)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(.regularMaterial)
            }
        }
    }

    private func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        themes.importTheme(from: url)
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
    @EnvironmentObject private var themes: ThemeStore

    let book: BookSummaryRecord
    let cover: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(themes.active.surfaceAlt)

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
                .foregroundStyle(themes.active.text)
                .lineLimit(2)

            Text(book.authors.isEmpty ? "Unknown author" : book.authors.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(themes.active.textMuted)
                .lineLimit(1)

            if let series = book.series {
                Text(series)
                    .font(.caption2)
                    .foregroundStyle(themes.active.textMuted.opacity(0.8))
                    .lineLimit(1)
            }
        }
    }
}

struct ExtensionsView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var themes: ThemeStore
    @Environment(\.dismiss) private var dismiss

    @State private var installing = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Extensions").font(.title3.weight(.semibold))
                Spacer()
                Button("Install bundle…") { installing = true }
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }

            Text("Schemes this build can mount: \(store.schemes.joined(separator: ", "))")
                .font(.caption)
                .foregroundStyle(themes.active.textMuted)

            if let error {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            List {
                ForEach(store.extensions, id: \.id) { ext in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(ext.name).font(.callout.weight(.medium))

                            Text(ext.version)
                                .font(.caption2)
                                .foregroundStyle(themes.active.textMuted)

                            if ext.builtin {
                                Text("built in")
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .background(themes.active.surfaceAlt, in: Capsule())
                            }

                            Spacer()

                            if !ext.builtin {
                                Toggle("Enabled", isOn: Binding(
                                    get: { ext.enabled },
                                    set: { enabled in
                                        do {
                                            try store.library?.setExtensionEnabled(id: ext.id, enabled: enabled)
                                        } catch {
                                            self.error = "\(error)"
                                        }

                                        store.loadExtensions()
                                    }
                                ))
                                .labelsHidden()

                                Button {
                                    do {
                                        try store.library?.uninstallExtension(id: ext.id)
                                    } catch {
                                        self.error = "\(error)"
                                    }

                                    store.loadExtensions()
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                            }
                        }

                        if !ext.description.isEmpty {
                            Text(ext.description)
                                .font(.caption)
                                .foregroundStyle(themes.active.textMuted)
                        }

                        HStack(spacing: 10) {
                            Label(ext.schemes.joined(separator: ", "), systemImage: "externaldrive")
                                .font(.caption2)
                                .foregroundStyle(themes.active.textMuted)

                            Label(signatureText(ext), systemImage: signatureIcon(ext))
                                .font(.caption2)
                                .foregroundStyle(ext.signature.hasPrefix("signed") ? .green : themes.active.textMuted)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 480)
        .background(themes.active.background)
        .foregroundStyle(themes.active.text)
        .fileImporter(
            isPresented: $installing,
            allowedContentTypes: [UTType(filenameExtension: "zip") ?? .archive],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case let .success(urls):
                guard let url = urls.first else { return }

                do {
                    _ = try store.library?.installExtension(zipPath: url.path)
                    store.loadExtensions()
                } catch {
                    self.error = "\(error)"
                }
            case let .failure(failure):
                self.error = "\(failure)"
            }
        }
    }

    private func signatureText(_ ext: ExtensionRecord) -> String {
        ext.signature.isEmpty ? "unsigned" : ext.signature
    }

    private func signatureIcon(_ ext: ExtensionRecord) -> String {
        ext.signature.hasPrefix("signed") ? "checkmark.seal" : "exclamationmark.triangle"
    }
}
