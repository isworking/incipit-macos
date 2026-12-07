import SwiftUI
import IncipitFFI
import UniformTypeIdentifiers

struct LibraryView: View {
    @EnvironmentObject private var store: LibraryStore

    @State private var selection: BookSummaryRecord?
    @State private var importing = false
    @State private var showExtensions = false

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 190), spacing: 24)]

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
        .task {
            if store.library == nil {
                store.open()
            }
        }
    }

    private var sidebar: some View {
        List(selection: $selection) {
            Section("Books") {
                ForEach(store.books, id: \.id) { book in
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
                    ForEach(store.books, id: \.id) { book in
                        BookCard(book: book, cover: store.covers[book.id])
                            .onTapGesture { selection = book }
                            .contextMenu {
                                Button("Export EPUB") { store.export(book) }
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
        }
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
