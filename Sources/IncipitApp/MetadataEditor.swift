import SwiftUI
import IncipitFFI

/// Edits the bibliographic record. Writes through `apply_metadata_patch`
/// with `overwrite: true`, because the reader is the authority here — a
/// patch that only fills gaps would silently drop what was typed.
struct MetadataEditor: View {
    @EnvironmentObject private var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    let book: BookSummaryRecord

    @State private var title: String = ""
    @State private var authors: String = ""
    @State private var series: String = ""
    @State private var seriesPosition: String = ""
    @State private var publisher: String = ""
    @State private var published: String = ""
    @State private var language: String = ""
    @State private var subjects: String = ""
    @State private var tags: String = ""
    @State private var summary: String = ""
    @State private var rating: Int = 0
    @State private var status: String = ""
    @State private var collections: String = ""
    @State private var loaded = false

    private static let statuses = ["unread", "reading", "finished"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Metadata").font(.title3.weight(.semibold))
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Save") { save() }
                    .keyboardShortcut(.defaultAction)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    field("Title", $title)
                    field("Authors (comma separated)", $authors)
                    field("Series", $series)
                    field("Series position", $seriesPosition)
                    field("Publisher", $publisher)
                    field("Published", $published)
                    field("Language", $language)
                    field("Subjects (comma separated)", $subjects)
                    field("Tags (comma separated)", $tags)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Description").font(.caption).foregroundStyle(.secondary)

                        TextEditor(text: $summary)
                            .frame(height: 110)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(.quaternary)
                            )
                    }

                    Divider()

                    HStack {
                        Text("Rating").frame(width: 120, alignment: .leading)

                        Picker("", selection: $rating) {
                            Text("None").tag(0)

                            ForEach(1...10, id: \.self) { value in
                                Text("\(value)").tag(value)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 100)
                    }

                    HStack {
                        Text("Status").frame(width: 120, alignment: .leading)

                        Picker("", selection: $status) {
                            Text("None").tag("")

                            ForEach(Self.statuses, id: \.self) { value in
                                Text(value.capitalized).tag(value)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 140)
                    }

                    field("Collections (comma separated)", $collections)
                }
                .padding(.vertical, 4)
            }
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 620)
        .onAppear(perform: load)
    }

    private func field(_ label: String, _ binding: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.callout)
                .frame(width: 220, alignment: .leading)

            TextField("", text: binding)
                .textFieldStyle(.roundedBorder)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true

        title = book.title
        authors = book.authors.joined(separator: ", ")

        if let seriesName = book.series {
            series = seriesName
        }

        guard let json = try? store.library?.getBook(bookId: book.id),
              let data = json.data(using: .utf8),
              let manifest = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return
        }

        publisher = manifest["publisher"] as? String ?? ""
        published = manifest["published"] as? String ?? ""
        language = manifest["language"] as? String ?? ""
        summary = manifest["description"] as? String ?? ""
        subjects = (manifest["subjects"] as? [String] ?? []).joined(separator: ", ")
        tags = (manifest["tags"] as? [String] ?? []).joined(separator: ", ")

        if let seriesObject = manifest["series"] as? [String: Any] {
            series = seriesObject["name"] as? String ?? series

            if let position = seriesObject["position"] as? Double {
                seriesPosition = position == floor(position)
                    ? String(Int(position))
                    : String(position)
            }
        }

        let userData = store.userData(bookId: book.id)
        rating = userData.rating ?? 0
        status = userData.readingStatus ?? ""
        collections = userData.collections.joined(separator: ", ")
    }

    private func save() {
        var patch: [String: Any] = [
            "title": title,
            "authors": split(authors).map { ["name": $0] },
            "subjects": split(subjects),
            "identifiers": []
        ]

        if !publisher.isEmpty { patch["publisher"] = publisher }
        if !published.isEmpty { patch["published"] = published }
        if !language.isEmpty { patch["language"] = language }
        if !summary.isEmpty { patch["description"] = summary }

        if !series.isEmpty {
            var seriesObject: [String: Any] = ["name": series]

            if let position = Double(seriesPosition) {
                seriesObject["position"] = position
            }

            patch["series"] = seriesObject
        }

        store.updateMetadata(bookId: book.id, patch: patch, overwrite: true)

        store.setRating(rating == 0 ? nil : rating, for: book.id)
        store.setStatus(status.isEmpty ? nil : status, for: book.id)

        // Tags and collections live in the manifest and user data
        // respectively; both are written through their own paths.
        store.setTags(bookId: book.id, tags: split(tags))
        store.setCollections(bookId: book.id, collections: split(collections))

        dismiss()
    }

    private func split(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}
