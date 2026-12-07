import SwiftUI
import IncipitFFI

struct ReaderView: View {
    @EnvironmentObject private var store: LibraryStore
    @EnvironmentObject private var themes: ThemeStore

    let book: BookSummaryRecord
    let volume: Volume

    @State private var chapterIndex = 0
    @State private var blocks: [Block] = []
    @State private var page = 0
    @State private var pageCount = 1
    @State private var typography = Typography()
    @State private var showContents = false
    @State private var showBookmarks = false
    @State private var chrome = true
    @State private var bookmarks: [StoredBookmark] = []

    private var chapter: Chapter? {
        volume.chapters.indices.contains(chapterIndex) ? volume.chapters[chapterIndex] : nil
    }

    var body: some View {
        ZStack {
            themes.active.reading.ignoresSafeArea()

            VStack(spacing: 0) {
                if chrome {
                    header
                }

                PaginatedText(
                    blocks: blocks,
                    typography: typography,
                    palette: themes.active,
                    chapterKey: chapter?.href ?? "",
                    page: $page,
                    pageCount: $pageCount,
                    onPageChange: { current, total in
                        saveProgress()
                    },
                    onChapterBoundary: { direction in
                        moveChapter(direction)
                    },
                    onLink: { target in
                        follow(link: target)
                    },
                    imageProvider: { src in
                        resolveImage(src)
                    }
                )
                .padding(.horizontal, 44)
                .padding(.vertical, 28)

                if chrome {
                    footer
                }
            }
        }
        .navigationTitle(book.title)
        .toolbar {
            ToolbarItemGroup {
                Button {
                    showContents = true
                } label: {
                    Label("Contents", systemImage: "list.bullet")
                }

                Button {
                    addBookmark()
                } label: {
                    Label("Bookmark", systemImage: "bookmark")
                }
                .help("Bookmark this page")

                Button {
                    bookmarks = store.bookmarks(bookId: book.id)
                    showBookmarks = true
                } label: {
                    Label("Bookmarks", systemImage: "bookmark.fill")
                }
                .help("Saved bookmarks")

                Menu {
                    Picker("Rating", selection: Binding(
                        get: { store.userData(bookId: book.id).rating ?? 0 },
                        set: { store.setRating($0 == 0 ? nil : $0, for: book.id) }
                    )) {
                        Text("Unrated").tag(0)

                        ForEach(1...10, id: \.self) { value in
                            Text("\(value)").tag(value)
                        }
                    }

                    Divider()

                    Picker("Status", selection: Binding(
                        get: { store.userData(bookId: book.id).readingStatus ?? "" },
                        set: { store.setStatus($0.isEmpty ? nil : $0, for: book.id) }
                    )) {
                        Text("None").tag("")
                        Text("Unread").tag("unread")
                        Text("Reading").tag("reading")
                        Text("Finished").tag("finished")
                    }
                } label: {
                    Label("Mark", systemImage: "star")
                }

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

                    Divider()

                    Text("Text size")
                    Slider(
                        value: Binding(
                            get: { typography.size },
                            set: { typography.size = $0 }
                        ),
                        in: 13...28,
                        step: 1
                    )
                } label: {
                    Label("Appearance", systemImage: "textformat")
                }
            }
        }
        .sheet(isPresented: $showBookmarks) {
            BookmarksView(
                bookmarks: bookmarks,
                chapters: volume.chapters,
                onSelect: { bookmark in
                    if let index = volume.chapters.firstIndex(where: { $0.href == bookmark.chapterHref }) {
                        loadChapter(index)

                        let target = Int((bookmark.fraction * Double(max(pageCount, 1))).rounded())
                        page = max(0, min(target, pageCount - 1))
                    }

                    showBookmarks = false
                },
                onDelete: { bookmark in
                    store.removeBookmark(bookId: book.id, bookmarkId: bookmark.id)
                    bookmarks = store.bookmarks(bookId: book.id)
                }
            )
        }
        .sheet(isPresented: $showContents) {
            ContentsView(volume: volume, current: chapterIndex) { index in
                loadChapter(index)
                showContents = false
            }
        }
        .onAppear(perform: restore)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(book.title)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)

                Text(chapter?.title ?? volume.title)
                    .font(.caption)
                    .foregroundStyle(themes.active.textMuted)
                    .lineLimit(1)
            }

            Spacer()

            if volume.chapters.count > 1 {
                Text("\(chapterIndex + 1)/\(volume.chapters.count)")
                    .font(.caption2)
                    .foregroundStyle(themes.active.textMuted)
            }
        }
        .foregroundStyle(themes.active.text)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            ProgressView(value: chapterProgress)
                .progressViewStyle(.linear)
                .tint(themes.active.accent)

            HStack {
                Button {
                    moveChapter(-1)
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                .disabled(chapterIndex == 0)
                .keyboardShortcut(.leftArrow, modifiers: [])

                Spacer()

                Text("Page \(page + 1) of \(max(pageCount, 1))")
                    .font(.caption2)
                    .foregroundStyle(themes.active.textMuted)

                Spacer()

                Button {
                    moveChapter(1)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.plain)
                .disabled(chapterIndex >= volume.chapters.count - 1)
                .keyboardShortcut(.rightArrow, modifiers: [])
            }
            .foregroundStyle(themes.active.text)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }

    private var chapterProgress: Double {
        let within = pageCount <= 1 ? 0 : Double(page) / Double(pageCount - 1)

        guard !volume.chapters.isEmpty else { return 0 }

        return (Double(chapterIndex) + within) / Double(volume.chapters.count)
    }

    // MARK: Actions

    private func loadChapter(_ index: Int) {
        guard volume.chapters.indices.contains(index) else { return }

        chapterIndex = index
        page = 0

        guard let chapter else {
            blocks = []
            return
        }

        blocks = store.blocks(bookId: book.id, volumeId: volume.id, path: chapter.href)

        if blocks.isEmpty {
            blocks = [
                Block(kind: "paragraph", runs: [
                    Run(
                        text: "This chapter could not be rendered.",
                        bold: false,
                        italic: true,
                        monospace: false,
                        link: nil
                    )
                ], image: nil)
            ]
        }
    }

    /// Resolves a chapter-relative href to a volume-relative path.
    private func resolve(_ href: String, relativeTo base: String) -> String {
        let decoded = href.removingPercentEncoding ?? href
        let path = decoded.split(separator: "#").first.map(String.init) ?? decoded

        if path.hasPrefix("/") {
            return String(path.dropFirst())
        }

        var components = base.split(separator: "/").map(String.init)
        components.removeLast()

        for part in path.split(separator: "/") {
            switch part {
            case ".": continue
            case "..": if !components.isEmpty { components.removeLast() }
            default: components.append(String(part))
            }
        }

        return components.joined(separator: "/")
    }

    private func resolveImage(_ src: String) -> NSImage? {
        guard let chapter else { return nil }

        let path = resolve(src, relativeTo: chapter.href)

        return store.asset(bookId: book.id, volumeId: volume.id, href: path)
    }

    /// Footnote and cross-reference links: jump when the target is another
    /// chapter of this volume, ignore in-page anchors.
    private func follow(link target: String) {
        guard let chapter else { return }

        let path = resolve(target, relativeTo: chapter.href)

        if let index = volume.chapters.firstIndex(where: { $0.href == path }) {
            loadChapter(index)
        }
    }

    private func moveChapter(_ direction: Int) {
        let target = chapterIndex + direction

        guard volume.chapters.indices.contains(target) else { return }

        loadChapter(target)
    }

    private func addBookmark() {
        guard let chapter else { return }

        let fraction = pageCount <= 1 ? 0 : Double(page) / Double(pageCount - 1)
        let excerpt = blocks.first { $0.kind == "paragraph" }?.runs.map(\.text).joined()

        store.addBookmark(
            bookId: book.id,
            volumeId: volume.id,
            chapterHref: chapter.href,
            fraction: fraction,
            excerpt: excerpt.map { String($0.prefix(80)) }
        )

        bookmarks = store.bookmarks(bookId: book.id)
    }

    private func restore() {
        let data = store.userData(bookId: book.id)

        if let stored = data.progress,
           let href = stored.chapterHref,
           let index = volume.chapters.firstIndex(where: { $0.href == href }) {
            chapterIndex = index
        } else {
            chapterIndex = 0
        }

        loadChapter(chapterIndex)

        if let stored = data.progress, let percent = stored.percent {
            let target = Int((percent * Double(max(pageCount, 1))).rounded())

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                page = max(0, min(target, pageCount - 1))
            }
        }
    }

    private func saveProgress() {
        guard let chapter else { return }

        store.saveProgress(
            bookId: book.id,
            volumeId: volume.id,
            chapterHref: chapter.href,
            percent: chapterProgress
        )
    }
}

struct ContentsView: View {
    let volume: Volume
    let current: Int
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(volume.title).font(.title3.weight(.semibold))
                Spacer()
                Button("Close") { dismiss() }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            List(volume.chapters.indices, id: \.self) { index in
                Button {
                    onSelect(index)
                } label: {
                    HStack {
                        Text(volume.chapters[index].title)
                            .font(.callout)
                            .fontWeight(index == current ? .semibold : .regular)

                        Spacer()

                        if index == current {
                            Image(systemName: "bookmark.fill")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .frame(minWidth: 420, minHeight: 480)
    }
}
