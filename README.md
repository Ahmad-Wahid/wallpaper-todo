# WallpaperTodo

A lightweight, native macOS (AppKit) floatable desktop to-do list that lets you manage tasks for each calendar day.

## Features
- **Per-Day To-Do Lists:** Add, complete, and delete tasks for any calendar day.
- **Day Navigation:** Switch backward and forward between days (`<` / `>`), or jump back to **Today**.
- **Floatable & Position-Persistent:** Drag the card anywhere on your desktop; its position is remembered across restarts.
- **Menu Bar Controls:** Quick access to **Jump to Today** (`⌘T`), **Previous/Next Day** (`⌘[` / `⌘]`), **Launch at Login**, and **Quit** (`⌘Q`).
- **Local Persistence:** Tasks are automatically saved to `~/Library/Application Support/WallpaperTodo/todos.json`.
- **Lightweight:** Built with pure AppKit (no SwiftUI/Electron overhead).

## Build & Run

Compile the `.app` bundle using `swiftc` (requires macOS 14.0+ and Xcode Command Line Tools):

```bash
mkdir -p WallpaperTodo.app/Contents/MacOS
swiftc -O -parse-as-library \
  -target arm64-apple-macosx14.0 \
  -sdk $(xcrun --show-sdk-path) \
  -framework AppKit \
  Sources/WallpaperTodo/TodoStore.swift \
  Sources/WallpaperTodo/TodoViewController.swift \
  Sources/WallpaperTodo/App.swift \
  -o WallpaperTodo.app/Contents/MacOS/WallpaperTodo
```

Launch the app:

```bash
open WallpaperTodo.app
```

Restart after rebuilding:

```bash
killall WallpaperTodo && open WallpaperTodo.app
```

To start automatically when you log in, click the **checklist icon** in the macOS menu bar and enable **Launch at Login**.
