import SwiftUI
import IncipitFFI

struct ReaderView: View {
    @EnvironmentObject private var store: LibraryStore

    let book: BookSummaryRecord
    let volume: Volume

    @State private var chapterIndex = 0
    @State private var blocks: [Block] = []
    @State private var page = 0
    @State private var pageCount = 1
    @State private var theme: ReaderTheme = .day
    @State private var typography = Typography()
    @State private var showContents = false
    @State private var chrome = true

    private var chapter: Chapter? {
        volume.chapters.indices.contains(chapterIndex) ? volume.chapters[chapterIndex] : nil
    }

    var body: some View {
        ZStack {
            theme.background.ignoresSafeArea()

            VStack(spacing: 0) {
                if chrome {
                    header
                }

                PaginatedText(
                    blocks: blocks,
                    typography: typography,
                    theme: theme,
                    chapterKey: chapter?.href ?? "",
                    page: $page,
                    pageCount: $pageCount,
                    onPageChange: { current, total in
                        saveProgress()
                    },
                    onChapterBoundary: { direction in
                        moveChapter(direction)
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

                Menu {
                    Picker("Theme", selection: $theme) {
                        ForEach(ReaderTheme.allCases) { theme in
                            Text(theme.name).tag(theme)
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
                    .foregroundStyle(theme.foreground.opacity(0.6))
                    .lineLimit(1)
            }

            Spacer()

            if volume.chapters.count > 1 {
                Text("\(chapterIndex + 1)/\(volume.chapters.count)")
                    .font(.caption2)
                    .foregroundStyle(theme.foreground.opacity(0.5))
            }
        }
        .foregroundStyle(theme.foreground)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var footer: some View {
        VStack(spacing: 6) {
            ProgressView(value: chapterProgress)
                .progressViewStyle(.linear)
                .tint(theme.foreground.opacity(0.35))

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
                    .foregroundStyle(theme.foreground.opacity(0.5))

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
            .foregroundStyle(theme.foreground)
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
                    Run(text: "This chapter could not be rendered.", bold: false, italic: true, monospace: false)
                ])
            ]
        }
    }

    private func moveChapter(_ direction: Int) {
        let target = chapterIndex + direction

        guard volume.chapters.indices.contains(target) else { return }

        loadChapter(target)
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
