# Clipboard Shelf

Clipboard Shelf is a lightweight clipboard history manager for macOS. It keeps the last 10 copied items, including text, screenshots, and other copied images, so you can retrieve them without copying again.

## Features

- Stores the last 10 clipboard items.
- Captures plain text and image data, including screenshots.
- Persists history across launches.
- Opens from anywhere with `⌘⇧V`.
- Displays history in a simple window with clickable entries.
- Copies the selected item back to the clipboard and sends `⌘V` to paste it into the active app.
- Runs as a menu bar utility and can also be opened from the Dock.

## How to use

1. Launch `ClipboardShelf.app`.
2. Copy text or take a screenshot normally.
3. Press `⌘⇧V` to open Clipboard Shelf.
4. Click a history item to paste it into the app you were using.

If automatic pasting does not work, enable Accessibility access:

**System Settings → Privacy & Security → Accessibility → Clipboard Shelf**

The permission is required because macOS must allow Clipboard Shelf to send `⌘V` to the active application.

## Build

The project builds directly with Apple Clang and does not require Xcode:

```sh
./build-app.sh
```

The script compiles the AppKit source, creates `ClipboardShelf.app`, signs it locally, and attempts to launch it.

The app requires macOS 13 or newer.

## Storage

Clipboard Shelf stores its history here:

```text
~/Library/Application Support/ClipboardShelf/
```

Text metadata is stored in `history.json`. Copied images are stored as PNG files. Only the newest 10 entries are retained.

## Project structure

- `Sources/ClipboardShelfObjC/main.m` — native AppKit implementation.
- `Sources/ClipboardShelf/main.swift` — original Swift implementation.
- `Info.plist` — application metadata.
- `build-app.sh` — direct Clang build and app-bundle script.
