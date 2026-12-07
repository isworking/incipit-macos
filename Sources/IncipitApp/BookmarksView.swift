import SwiftUI
import IncipitFFI

struct BookmarksView: View {
    let bookmarks: [StoredBookmark]
    let chapters: [Chapter]
    let onSelect: (StoredBookmark) -> Void
    let onDelete: (StoredBookmark) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Bookmarks").font(.title3.weight(.semibold))
                Spacer()
                Button("Close") { dismiss() }
            }

            if bookmarks.isEmpty {
                ContentUnavailableView(
                    "No bookmarks",
                    systemImage: "bookmark",
                    description: Text("Use the bookmark button while reading.")
                )
            } else {
                List {
                    ForEach(bookmarks) { bookmark in
                        HStack(alignment: .top) {
                            Button {
                                onSelect(bookmark)
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(chapterTitle(bookmark))
                                        .font(.callout.weight(.medium))

                                    if let excerpt = bookmark.excerpt, !excerpt.isEmpty {
                                        Text(excerpt)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }

                                    Text("\(Int(bookmark.fraction * 100))% through the chapter")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                onDelete(bookmark)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 420)
    }

    private func chapterTitle(_ bookmark: StoredBookmark) -> String {
        chapters.first { $0.href == bookmark.chapterHref }?.title ?? bookmark.chapterHref
    }
}
