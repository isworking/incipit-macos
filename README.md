# Incipit for macOS

The native macOS client for [Incipit](https://github.com/isworking/incipit), a
content-addressed ebook library format. It is a SwiftUI app on the shared
Rust core, through `incipit-ffi` over UniFFI.

## Status: scaffold

The app builds and runs (`swift run`). The reader follows the Play Books
reading model:

- Library: cover grid, sort and filter by author, series or tag, full-text
  search.
- Reader: paginated chapters, page turns that follow the drag with a curl at
  the page edge, tap zones and keyboard navigation.
- Table-of-contents drawer, bookmarks, reading progress.
- Day, sepia and night themes; font size and family controls.
- EPUB import and export from the toolbar.
- Collections and reading status.

## Build

```
swift run
```

The client needs the `incipit-ffi` dynamic library from the
[incipit](https://github.com/isworking/incipit) repository. The FFI surface
for library operations exists; the extension and reader calls are still
being wired up.
