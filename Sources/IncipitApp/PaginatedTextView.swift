import AppKit
import SwiftUI
import IncipitFFI

/// A page of laid-out text, drawn with TextKit.
///
/// One `NSTextStorage` holds the whole chapter; every page gets its own
/// `NSTextContainer`, so page boundaries are computed from real glyph layout
/// rather than guessed from character counts. That is what makes a chapter
/// break at the same place every time, at any font size and window width.
final class PageCanvas: NSView {
    private let textStorage = NSTextStorage()
    private let layoutManager = NSLayoutManager()
    private var containers: [NSTextContainer] = []
    private var pageRanges: [NSRange] = []

    private(set) var pageCount = 1
    private(set) var page = 0

    var onPageChange: ((Int, Int) -> Void)?
    var onTap: ((CGFloat) -> Void)?
    var onLink: ((String) -> Void)?
    var onPageTurn: ((Int) -> Void)?

    var foreground: NSColor = .textColor {
        didSet { needsDisplay = true }
    }

    private var dragOffset: CGFloat = 0
    private var dragDirection: Int = 0
    private var animating = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true

        textStorage.addLayoutManager(layoutManager)

        let recognizer = NSPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(recognizer)

        let click = NSClickGestureRecognizer(target: self, action: #selector(handleClick(_:)))
        addGestureRecognizer(click)
    }

    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }

    // MARK: Layout

    func setText(_ attributed: NSAttributedString, resetting: Bool = true) {
        textStorage.setAttributedString(attributed)

        if resetting {
            page = 0
        }

        relayout()

        onPageChange?(page, pageCount)
    }

    func setForeground(_ color: NSColor) {
        foreground = color
        needsDisplay = true
    }

    private func relayout() {
        let size = bounds.size

        guard size.width > 40, size.height > 40 else { return }

        while !containers.isEmpty {
            layoutManager.removeTextContainer(at: layoutManager.textContainers.count - 1)
            containers.removeLast()
        }

        pageRanges.removeAll()

        layoutManager.usesFontLeading = true

        var glyphIndex = 0
        let total = layoutManager.numberOfGlyphs

        repeat {
            let container = NSTextContainer(size: CGSize(width: size.width, height: size.height))
            container.lineFragmentPadding = 0
            container.widthTracksTextView = false
            container.heightTracksTextView = false

            layoutManager.insertTextContainer(container, at: containers.count + 1)

            layoutManager.ensureLayout(for: container)

            let range = layoutManager.glyphRange(for: container)

            containers.append(container)
            pageRanges.append(range)

            if range.length == 0 {
                break
            }

            glyphIndex = NSMaxRange(range)
        } while glyphIndex < total

        pageCount = max(pageRanges.count, 1)
        page = min(page, pageCount - 1)

        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size

        super.setFrameSize(newSize)

        if changed {
            relayout()
            onPageChange?(page, pageCount)
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        guard page < pageRanges.count else { return }

        let range = pageRanges[page]
        let origin = CGPoint(x: -dragOffset, y: 0)

        // Draw the page being turned out, plus the next one sliding in, so a
        // drag reads as movement rather than a cut.
        if dragOffset != 0, let neighbour = neighbourPage() {
            let neighbourOrigin = CGPoint(
                x: -dragOffset + (dragDirection > 0 ? bounds.width : -bounds.width),
                y: 0
            )

            drawPage(neighbour, at: neighbourOrigin)
        }

        drawPage(page, at: origin)
    }

    private func neighbourPage() -> Int? {
        let target = page + dragDirection

        guard target >= 0, target < pageRanges.count else { return nil }

        return target
    }

    private func drawPage(_ index: Int, at origin: CGPoint) {
        guard index < pageRanges.count else { return }

        let range = pageRanges[index]

        guard range.length > 0 else { return }

        layoutManager.drawGlyphs(forGlyphRange: range, at: origin)
    }

    // MARK: Interaction

    @objc private func handleClick(_ recognizer: NSClickGestureRecognizer) {
        let point = recognizer.location(in: self)

        if let link = link(at: point) {
            onLink?(link)
            return
        }

        let fraction = point.x / max(bounds.width, 1)

        if fraction < 0.3 {
            turn(-1)
        } else if fraction > 0.7 {
            turn(1)
        } else {
            onTap?(fraction)
        }
    }

    @objc private func handlePan(_ recognizer: NSPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)

        switch recognizer.state {
        case .began:
            dragOffset = 0
            dragDirection = 0
            animating = false

        case .changed:
            dragOffset = translation.x
            dragDirection = translation.x < 0 ? 1 : -1
            needsDisplay = true

        case .ended, .cancelled:
            let threshold = bounds.width * 0.18

            if abs(translation.x) > threshold {
                turn(translation.x < 0 ? 1 : -1)
            } else {
                animateDrag(to: 0, direction: dragDirection, then: nil)
            }

        default:
            break
        }
    }

    /// Resolves a click to a link target, so footnotes and cross-references
    /// work without an HTML view.
    private func link(at point: CGPoint) -> String? {
        guard page < containers.count else { return nil }

        let container = containers[page]

        let usedRect = layoutManager.usedRect(for: container)
        let origin = CGPoint(x: point.x, y: point.y - usedRect.minY)

        let glyphIndex = layoutManager.glyphIndex(for: origin, in: container)
        let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)

        guard charIndex < textStorage.length else { return nil }

        return textStorage.attribute(.link, at: charIndex, effectiveRange: nil) as? String
    }

    func turn(_ direction: Int) {
        let target = page + direction

        guard target >= 0, target < pageRanges.count, !animating else {
            if target >= pageRanges.count {
                onPageTurn?(1)
            } else if target < 0 {
                onPageTurn?(-1)
            }

            return
        }

        animateDrag(to: direction > 0 ? bounds.width : -bounds.width, direction: direction) {
            self.page = target
            self.dragOffset = 0
            self.needsDisplay = true
            self.onPageChange?(self.page, self.pageCount)
        }
    }

    func goToPage(_ index: Int) {
        guard index >= 0, index < pageRanges.count else { return }

        page = index
        needsDisplay = true
        onPageChange?(page, pageCount)
    }

    private func animateDrag(to value: CGFloat, direction: Int, then completion: (() -> Void)?) {
        animating = true
        dragDirection = direction

        let start = dragOffset
        let startTime = CACurrentMediaTime()
        let duration: CFTimeInterval = 0.22

        func step() {
            let progress = min((CACurrentMediaTime() - startTime) / duration, 1)
            let eased = 1 - pow(1 - progress, 3)

            self.dragOffset = start + (value - start) * CGFloat(eased)
            self.needsDisplay = true

            if progress < 1 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 120.0, execute: step)
            } else {
                self.animating = false
                completion?()
            }
        }

        step()
    }
}

/// SwiftUI wrapper. Rebuilt text arrives as styled blocks; page state stays in
/// Swift so a window resize re-paginates without losing the reader's place.
struct PaginatedText: NSViewRepresentable {
    let blocks: [Block]
    let typography: Typography
    let theme: ReaderTheme
    let chapterKey: String

    @Binding var page: Int
    @Binding var pageCount: Int

    var onPageChange: (Int, Int) -> Void
    var onChapterBoundary: (Int) -> Void
    var onLink: (String) -> Void
    var imageProvider: (String) -> NSImage?

    func makeNSView(context: Context) -> PageCanvas {
        let canvas = PageCanvas()

        canvas.onPageChange = { current, total in
            DispatchQueue.main.async {
                self.page = current
                self.pageCount = total
                self.onPageChange(current, total)
            }
        }

        canvas.onPageTurn = { direction in
            onChapterBoundary(direction)
        }

        canvas.onLink = { target in
            onLink(target)
        }

        return canvas
    }

    func updateNSView(_ canvas: PageCanvas, context: Context) {
        let attributed = TextBuilder.build(
            blocks: blocks,
            typography: typography,
            theme: theme,
            imageProvider: imageProvider
        )

        canvas.setForeground(NSColor(theme.foreground))

        if context.coordinator.chapterKey != chapterKey
            || context.coordinator.typography != typography {
            context.coordinator.chapterKey = chapterKey
            context.coordinator.typography = typography

            canvas.setText(attributed, resetting: true)

            DispatchQueue.main.async {
                if page > 0 {
                    canvas.goToPage(page)
                }
            }
        } else if context.coordinator.blockCount != blocks.count {
            context.coordinator.blockCount = blocks.count
            canvas.setText(attributed, resetting: false)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator {
        var chapterKey: String = ""
        var typography: Typography?
        var blockCount: Int = -1
    }
}

/// Turns core's styled blocks into an attributed string.
enum TextBuilder {
    static func build(
        blocks: [Block],
        typography: Typography,
        theme: ReaderTheme,
        imageProvider: (String) -> NSImage?
    ) -> NSAttributedString {
        let output = NSMutableAttributedString()
        let colour = NSColor(theme.foreground)

        for (index, block) in blocks.enumerated() {
            if block.kind == "image" {
                if let src = block.image, let image = imageProvider(src) {
                    let attachment = NSTextAttachment()
                    attachment.image = image

                    // Fit the picture to the text column, keeping its ratio.
                    let maxWidth = 520.0
                    let ratio = image.size.height / max(image.size.width, 1)
                    let width = min(image.size.width, maxWidth)

                    attachment.bounds = CGRect(
                        x: 0,
                        y: 0,
                        width: width,
                        height: width * ratio
                    )

                    let paragraph = NSMutableAttributedString(attachment: attachment)
                    paragraph.append(NSAttributedString(string: "\n"))
                    paragraph.addAttribute(
                        .paragraphStyle,
                        value: paragraphStyle(typography: typography, before: 14, after: 14),
                        range: NSRange(location: 0, length: paragraph.length)
                    )

                    output.append(paragraph)
                }

                continue
            }

            if block.kind == "rule" {
                let rule = NSMutableAttributedString(string: "\u{2022}\u{2022}\u{2022}\n")

                rule.addAttributes(
                    [
                        .font: NSFont.systemFont(ofSize: typography.size * 0.7),
                        .foregroundColor: colour.withAlphaComponent(0.35),
                        .paragraphStyle: paragraphStyle(typography: typography, before: 10, after: 10)
                    ],
                    range: NSRange(location: 0, length: rule.length)
                )

                output.append(rule)
                continue
            }

            let text = block.runs.map(\.text).joined()

            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            let paragraph = NSMutableAttributedString()

            for run in block.runs {
                var runAttributes = attributes(
                    for: run,
                    kind: block.kind,
                    typography: typography,
                    colour: colour
                )

                if let link = run.link {
                    runAttributes[.link] = link
                    runAttributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
                }

                paragraph.append(NSAttributedString(string: run.text, attributes: runAttributes))
            }

            let style = paragraphStyle(
                typography: typography,
                before: spacingBefore(kind: block.kind, index: index),
                after: spacingAfter(kind: block.kind)
            )

            paragraph.addAttribute(
                .paragraphStyle,
                value: style,
                range: NSRange(location: 0, length: paragraph.length)
            )

            paragraph.append(NSAttributedString(string: "\n"))
            output.append(paragraph)
        }

        return output
    }

    private static func attributes(
        for run: Run,
        kind: String,
        typography: Typography,
        colour: NSColor
    ) -> [NSAttributedString.Key: Any] {
        let size = fontSize(kind: kind, typography: typography)
        var font = run.monospace
            ? NSFont.monospacedSystemFont(ofSize: size * 0.94, weight: run.bold ? .semibold : .regular)
            : NSFont(name: typography.family, size: size) ?? NSFont.systemFont(ofSize: size)

        var traits: NSFontDescriptor.SymbolicTraits = []

        if run.bold { traits.insert(.bold) }
        if run.italic { traits.insert(.italic) }

        if !traits.isEmpty {
            let descriptor = font.fontDescriptor.withSymbolicTraits(traits)

            font = NSFont(descriptor: descriptor, size: size) ?? font
        }

        return [
            .font: font,
            .foregroundColor: run.italic && kind == "quote" ? colour.withAlphaComponent(0.85) : colour
        ]
    }

    private static func fontSize(kind: String, typography: Typography) -> CGFloat {
        switch kind {
        case "heading1": typography.size * 1.6
        case "heading2": typography.size * 1.35
        case "heading3": typography.size * 1.18
        case "heading4": typography.size * 1.06
        case "preformatted": typography.size * 0.9
        default: typography.size
        }
    }

    private static func spacingBefore(kind: String, index: Int) -> CGFloat {
        if index == 0 { return 0 }

        switch kind {
        case "heading1": return 28
        case "heading2": return 22
        case "heading3", "heading4": return 16
        case "quote": return 12
        default: return 10
        }
    }

    private static func spacingAfter(kind: String) -> CGFloat {
        switch kind {
        case "heading1", "heading2": return 14
        case "heading3", "heading4": return 10
        default: return 6
        }
    }

    private static func paragraphStyle(
        typography: Typography,
        before: CGFloat,
        after: CGFloat
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()

        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        style.lineHeightMultiple = typography.lineHeight / 1.2
        style.hyphenationFactor = 0.9
        style.alignment = .justified

        return style
    }
}

extension NSColor {
    convenience init(_ color: Color) {
        self.init(color)
    }
}
