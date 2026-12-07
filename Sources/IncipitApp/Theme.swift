import SwiftUI
import AppKit
import IncipitFFI

// MARK: - Palette (mirrors core's theme schema)

struct Palette: Decodable, Identifiable, Hashable {
    struct Colors: Decodable, Hashable {
        let background: String
        let surface: String
        let surfaceAlt: String
        let border: String
        let text: String
        let textMuted: String
        let accent: String
        let accentText: String
        let selection: String
        let link: String
        let reading: String
        let readingText: String

        enum CodingKeys: String, CodingKey {
            case background, surface, border, text, accent, selection, link, reading
            case surfaceAlt = "surface_alt"
            case textMuted = "text_muted"
            case accentText = "accent_text"
            case readingText = "reading_text"
        }
    }

    struct Reader: Decodable, Hashable {
        let maxWidth: UInt32?
        let lineHeight: Double?
        let fontFamily: String?
        let fontSize: Double?

        enum CodingKeys: String, CodingKey {
            case maxWidth = "max_width"
            case lineHeight = "line_height"
            case fontFamily = "font_family"
            case fontSize = "font_size"
        }
    }

    let id: String
    let name: String
    let appearance: String
    let colors: Colors
    let reader: Reader

    var isDark: Bool { appearance == "dark" }

    var background: Color { Color(hex: colors.background) }
    var surface: Color { Color(hex: colors.surface) }
    var surfaceAlt: Color { Color(hex: colors.surfaceAlt) }
    var border: Color { Color(hex: colors.border) }
    var text: Color { Color(hex: colors.text) }
    var textMuted: Color { Color(hex: colors.textMuted) }
    var accent: Color { Color(hex: colors.accent) }
    var accentText: Color { Color(hex: colors.accentText) }
    var selection: Color { Color(hex: colors.selection) }
    var link: Color { Color(hex: colors.link) }
    var reading: Color { Color(hex: colors.reading) }
    var readingText: Color { Color(hex: colors.readingText) }

    var nsReading: NSColor { NSColor(Color(hex: colors.reading)) }
    var nsReadingText: NSColor { NSColor(Color(hex: colors.readingText)) }
    var nsLink: NSColor { NSColor(Color(hex: colors.link)) }
    var nsSelection: NSColor { NSColor(Color(hex: colors.selection)) }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex

        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = .gray
            return
        }

        self.init(
            .sRGB,
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255,
            opacity: 1
        )
    }
}

// MARK: - Theme store

@MainActor
final class ThemeStore: ObservableObject {
    @Published private(set) var palettes: [Palette] = []
    @Published var themeID: String {
        didSet {
            UserDefaults.standard.set(themeID, forKey: Self.themeKey)
        }
    }

    @Published var appearanceOverride: String {
        didSet {
            UserDefaults.standard.set(appearanceOverride, forKey: Self.appearanceKey)
        }
    }

    @Published var error: String?

    private static let themeKey = "incipit.theme"
    private static let appearanceKey = "incipit.appearance"

    init() {
        themeID = UserDefaults.standard.string(forKey: Self.themeKey) ?? "catppuccin-mocha"
        appearanceOverride = UserDefaults.standard.string(forKey: Self.appearanceKey) ?? "system"

        reload()
    }

    var active: Palette {
        palettes.first { $0.id == themeID }
            ?? palettes.first
            ?? fallback
    }

    /// System / light / dark, applied on top of the chosen theme.
    var colorScheme: ColorScheme? {
        switch appearanceOverride {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    func reload() {
        guard let library = try? IncipitLibrary.open(path: LibraryStore.defaultLibraryPath) else {
            // No library yet: built-in palettes still need to exist so the
            // window is usable before one is created.
            palettes = [fallback]
            return
        }

        guard let json = try? library.themes(),
              let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([Palette].self, from: data)
        else {
            palettes = [fallback]
            return
        }

        palettes = decoded
    }

    func select(_ palette: Palette) {
        themeID = palette.id
    }

    /// Imports a theme document, e.g. a Catppuccin port hand-edited by the
    /// user, and selects it.
    func importTheme(from url: URL) {
        guard let data = try? Data(contentsOf: url),
              let json = String(data: data, encoding: .utf8)
        else {
            error = "Cannot read that file."
            return
        }

        guard let library = try? IncipitLibrary.open(path: LibraryStore.defaultLibraryPath) else {
            error = "Open a library first."
            return
        }

        do {
            let id = try library.saveTheme(themeJson: json)

            reload()
            themeID = id
        } catch {
            self.error = "\(error)"
        }
    }

    func delete(_ palette: Palette) {
        guard let library = try? IncipitLibrary.open(path: LibraryStore.defaultLibraryPath) else {
            return
        }

        do {
            try library.deleteTheme(id: palette.id)

            if themeID == palette.id {
                themeID = "catppuccin-mocha"
            }

            reload()
        } catch {
            self.error = "\(error)"
        }
    }

    /// Written to disk so a reader can hand their theme to someone else.
    func export(_ palette: Palette) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(palette.id).json"
        panel.prompt = "Export"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let library = try? IncipitLibrary.open(path: LibraryStore.defaultLibraryPath),
              let json = try? library.theme(id: palette.id)
        else {
            return
        }

        try? json.write(to: url, atomically: true, encoding: .utf8)
    }

    private var fallback: Palette {
        Palette(
            id: "catppuccin-mocha",
            name: "Catppuccin Mocha",
            appearance: "dark",
            colors: Palette.Colors(
                background: "#1e1e2e",
                surface: "#313244",
                surfaceAlt: "#45475a",
                border: "#585b70",
                text: "#cdd6f4",
                textMuted: "#a6adc8",
                accent: "#cba6f7",
                accentText: "#1e1e2e",
                selection: "#585b70",
                link: "#89b4fa",
                reading: "#1e1e2e",
                readingText: "#cdd6f4"
            ),
            reader: Palette.Reader(maxWidth: 720, lineHeight: 1.6, fontFamily: nil, fontSize: nil)
        )
    }
}
