# Incipit for macOS

The native macOS client for [Incipit](https://github.com/isworking/incipit) —
a content-addressed ebook library format — built with SwiftUI on the shared
Rust core (`incipit-ffi` over UniFFI).

## Status: scaffold

The app builds and runs (`swift run`). The full client is under
construction; the planned feature set mirrors Google Play Books' reader:

- Library: cover grid, sort/filter by author/series/tag, full-text search
- Reader: paginated chapters, Play Books–style page-turn animation
  (drag-follow with curl edge), tap zones, keyboard navigation
- Table of contents drawer, in-book bookmarks and progress sync
- Day / sepia / night themes, font size and family controls
- Import (EPUB) and export straight from the toolbar
- Collections and reading status

## Build

```
swift run
```

Requires the `incipit-ffi` dynamic library from the
[incipit](https://github.com/isworking/incipit) repository once the FFI
wiring lands (see `MakeBindings.md` there).
