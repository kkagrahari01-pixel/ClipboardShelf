# Clipboard Shelf for macOS

Clipboard Shelf is a small native menu bar utility that keeps the last 10 copied items. It captures plain text and images, including screenshots copied with `⌘⇧4`/`⌘⇧5`, stores the history in Application Support, and lets you click an item to copy it again.

## Build and run

This is a native AppKit executable and requires macOS 13 or newer. The runnable build uses the Apple Clang compiler already included with macOS; Xcode is not required.

```sh
./build-app.sh
```

The app appears as a clipboard icon in the menu bar. Quit it from the process/menu bar controls when needed.

The history is stored at:

`~/Library/Application Support/ClipboardShelf/`

Only the most recent 10 entries are retained. Image data is saved as PNG files; text is stored in `history.json`.

## Notes

The app copies a selected history item back to the system pasteboard. macOS does not allow an app to paste into another app without Accessibility permission, so the normal workflow is: click an item here, then press `⌘V` in the destination app.
