import Foundation
import SwiftUI
import IncipitFFI

// MARK: - Wire types mirrored from the core JSON

struct Volume: Decodable, Identifiable {
    let id: String
    let title: String
    let description: String?
    let coverImageRef: CoverRef?
    let chapters: [Chapter]

    enum CodingKeys: String, CodingKey {
        case id, title, description, chapters
        case coverImageRef = "cover_image_ref"
    }
}

struct CoverRef: Decodable {
    let digest: String
    let mediaType: String

    enum CodingKeys: String, CodingKey {
        case digest
        case mediaType = "media_type"
    }
}

struct Chapter: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let href: String
}

struct Block: Decodable, Identifiable {
    let kind: String
    let runs: [Run]
    let image: String?

    var id: String { "\(kind)-\(runs.first?.text.prefix(16) ?? "")-\(runs.count)-\(image ?? "")" }
}

struct Run: Decodable {
    let text: String
    let bold: Bool
    let italic: Bool
    let monospace: Bool
    let link: String?
}

// MARK: - User data

struct StoredProgress: Codable {
    var volumeId: String?
    var chapterHref: String?
    var percent: Double?
}

struct StoredUserData: Codable {
    var version: Int = 1
    var rating: Int?
    var collections: [String] = []
    var readingStatus: String?
    var progress: StoredProgress?
    var lastOpenedAt: UInt64?
    var bookmarks: [StoredBookmark] = []

    enum CodingKeys: String, CodingKey {
        case version, rating, collections, progress, bookmarks
        case readingStatus = "reading_status"
        case lastOpenedAt = "last_opened_at"
    }
}

struct StoredBookmark: Codable, Identifiable, Hashable {
    let id: String
    let volumeId: String
    let chapterHref: String
    let fraction: Double
    let excerpt: String?
    let createdAt: UInt64

    enum CodingKeys: String, CodingKey {
        case id, fraction, excerpt
        case volumeId = "volume_id"
        case chapterHref = "chapter_href"
        case createdAt = "created_at"
    }
}

// MARK: - Theme and typography

enum ReaderTheme: String, CaseIterable, Identifiable {
    case day, sepia, night

    var id: String { rawValue }

    var name: String {
        switch self {
        case .day: "Day"
        case .sepia: "Sepia"
        case .night: "Night"
        }
    }

    var background: Color {
        switch self {
        case .day: Color(white: 1.0)
        case .sepia: Color(red: 0.96, green: 0.93, blue: 0.85)
        case .night: Color(red: 0.07, green: 0.07, blue: 0.08)
        }
    }

    var foreground: Color {
        switch self {
        case .day: Color(white: 0.12)
        case .sepia: Color(red: 0.28, green: 0.22, blue: 0.14)
        case .night: Color(red: 0.82, green: 0.82, blue: 0.84)
        }
    }
}

struct Typography: Equatable {
    var size: CGFloat = 18
    var family: String = "New York"
    var lineHeight: CGFloat = 1.6
}

// MARK: - App model

@MainActor
final class LibraryStore: ObservableObject {
    @Published var books: [BookSummaryRecord] = []
    @Published var covers: [String: NSImage] = [:]
    @Published var query: String = ""
    @Published var status: String = ""
    @Published var extensions: [ExtensionRecord] = []
    @Published var schemes: [String] = []

    private(set) var library: IncipitLibrary?
    private var searchHits: Set<String> = []

    static var defaultLibraryPath: String {
        if let path = ProcessInfo.processInfo.environment["INCIPIT_LIBRARY"] {
            return path
        }

        return (NSHomeDirectory() as NSString).appendingPathComponent(".inci")
    }

    /// Opens a library at any registered location, e.g. fs, s3, GitHub.
    func openLocation(_ location: LibraryLocation) {
        do {
            let library = try IncipitLibrary.openLocation(
                uri: location.uri,
                configJson: location.configJson
            )

            self.library = library
            self.status = "Opened \(location.name)"
            self.covers = [:]
            self.reload()
            self.loadCovers()
            self.loadExtensions()
        } catch {
            self.library = nil
            self.books = []
            self.status = "cannot open \(location.name): \(error)"
        }
    }

    func open(path: String = LibraryStore.defaultLibraryPath) {
        do {
            let library = try IncipitLibrary.open(path: path)
            self.library = library
            self.status = "\(books.count) book(s) in \(path)"
            self.reload()
            self.loadCovers()
            self.loadExtensions()
        } catch {
            self.status = "cannot open \(path): \(error)"
        }
    }

    func reload() {
        guard let library else { return }

        do {
            let term = query.trimmingCharacters(in: .whitespaces)

            if term.isEmpty {
                books = try library.listBooks(author: nil, series: nil, tag: nil)
            } else {
                let hits = try library.search(term: term)
                let ids = Set(hits.map(\.bookId))

                books = try library.listBooks(author: nil, series: nil, tag: nil)
                    .filter { ids.contains($0.id) }
            }

            status = books.isEmpty
                ? "No books yet. Import an EPUB to get started."
                : "\(books.count) book(s)"
        } catch {
            status = "cannot list books: \(error)"
        }
    }

    func loadCovers() {
        guard let library else { return }

        for book in books where covers[book.id] == nil {
            if let data = try? library.cover(bookId: book.id),
               let image = NSImage(data: data) {
                covers[book.id] = image
            }
        }
    }

    func loadExtensions() {
        guard let library else { return }

        extensions = (try? library.extensions()) ?? []
        schemes = library.storageSchemes()
    }

    func importEpubs(_ urls: [URL]) {
        guard let library else { return }

        var imported = 0
        var failures: [String] = []

        for url in urls {
            do {
                _ = try library.importEpub(epubPath: url.path)
                imported += 1
            } catch {
                failures.append("\(url.lastPathComponent): \(error)")
            }
        }

        reload()
        loadCovers()

        status = failures.isEmpty
            ? "Imported \(imported) book(s)"
            : "Imported \(imported), \(failures.count) failed — \(failures.joined(separator: "; "))"
    }

    func export(_ book: BookSummaryRecord) {
        guard let library else { return }

        let panel = NSSavePanel()
        panel.nameFieldStringValue = book.title.replacingOccurrences(of: "/", with: "-")
        panel.canCreateDirectories = true
        panel.title = "Export EPUB"
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else { return }

        let directory = url.deletingLastPathComponent().path

        do {
            let result = try library.exportBook(bookId: book.id, outDir: directory)

            status = "Exported \(result.files.count) file(s)"
        } catch {
            status = "export failed: \(error)"
        }
    }

    func volume(bookId: String) -> Volume? {
        guard let library,
              let json = try? library.volumes(bookId: bookId),
              let data = json.data(using: .utf8),
              let entries = try? JSONDecoder().decode([VolumeEntryWire].self, from: data),
              let first = entries.first,
              let manifest = try? library.volume(bookId: bookId, volumeId: first.id),
              let manifestData = manifest.data(using: .utf8)
        else {
            return nil
        }

        return try? JSONDecoder().decode(Volume.self, from: manifestData)
    }

    func blocks(bookId: String, volumeId: String, path: String) -> [Block] {
        guard let library,
              let json = try? library.chapterBlocks(bookId: bookId, volumeId: volumeId, path: path),
              let data = json.data(using: .utf8)
        else {
            return []
        }

        return (try? JSONDecoder().decode([Block].self, from: data)) ?? []
    }

    func userData(bookId: String) -> StoredUserData {
        guard let library,
              let json = try? library.getUserData(bookId: bookId),
              let data = json.data(using: .utf8),
              let stored = try? JSONDecoder().decode(StoredUserData.self, from: data)
        else {
            return StoredUserData()
        }

        return stored
    }

    // MARK: Bookmarks, rating, status, assets

    func bookmarks(bookId: String) -> [StoredBookmark] {
        userData(bookId: bookId).bookmarks
    }

    func addBookmark(bookId: String, volumeId: String, chapterHref: String, fraction: Double, excerpt: String?) {
        _ = try? library?.addBookmark(
            bookId: bookId,
            volumeId: volumeId,
            chapterHref: chapterHref,
            fraction: fraction,
            excerpt: excerpt
        )
    }

    func removeBookmark(bookId: String, bookmarkId: String) {
        _ = try? library?.removeBookmark(bookId: bookId, bookmarkId: bookmarkId)
    }

    func setRating(_ rating: Int?, for bookId: String) {
        _ = try? library?.setRating(bookId: bookId, rating: rating.map(UInt8.init))
    }

    func setTags(bookId: String, tags: [String]) {
        _ = try? library?.setTags(bookId: bookId, tags: tags)
    }

    func setCollections(bookId: String, collections: [String]) {
        _ = try? library?.setCollections(bookId: bookId, collections: collections)
    }

    func setStatus(_ status: String?, for bookId: String) {
        _ = try? library?.setReadingStatus(bookId: bookId, status: status)
    }

    /// Image bytes for a chapter asset, e.g. an `<img src>` inside a chapter.
    func asset(bookId: String, volumeId: String, href: String) -> NSImage? {
        guard let library,
              let bytes = try? library.asset(bookId: bookId, volumeId: volumeId, href: href)
        else {
            return nil
        }

        return NSImage(data: bytes)
    }

    func updateMetadata(bookId: String, patch: [String: Any], overwrite: Bool) {
        guard let data = try? JSONSerialization.data(withJSONObject: patch),
              let json = String(data: data, encoding: .utf8)
        else {
            return
        }

        _ = try? library?.applyMetadataPatch(bookId: bookId, patchJson: json, overwrite: overwrite)

        reload()
        loadCovers()
    }

    func saveProgress(bookId: String, volumeId: String, chapterHref: String, percent: Double) {
        guard let library else { return }

        var data = userData(bookId: bookId)
        data.progress = StoredProgress(
            volumeId: volumeId,
            chapterHref: chapterHref,
            percent: percent
        )
        data.lastOpenedAt = UInt64(Date().timeIntervalSince1970)

        guard let encoded = try? JSONEncoder().encode(data),
              let json = String(data: encoded, encoding: .utf8)
        else {
            return
        }

        _ = try? library.saveUserData(bookId: bookId, userDataJson: json)
    }
}

struct VolumeEntryWire: Decodable, Identifiable {
    let id: String
    let title: String
    let volumeNumber: UInt32?

    enum CodingKeys: String, CodingKey {
        case id, title
        case volumeNumber = "volume_number"
    }
}
