# Writer

A macOS-only writing app built with Flutter for one job: giving you a quiet, dark place to write.

Writer is intentionally narrow in scope. It is not trying to be a general-purpose document suite or a code editor in disguise. The interface stays mostly out of the way, formatting controls hide until needed, and the writing surface is designed to feel calm rather than sterile.

## Why This Exists

The project started from a simple goal: replace bright, busy writing tools with something more focused and more humane.

Writer is built around a few constraints:

- macOS only
- dark themes only
- local files first
- minimal chrome
- fast keyboard-driven writing
- enough structure for poetry and prose, without turning into a heavy editor

## What It Does

### Writing Experience

- Full-window editor with minimal distractions
- Hover-revealed top and bottom controls
- Optional pinned menus that stay visible without covering the text
- Adjustable font, font size, line height, and list line width
- Ambient visual polish: subtle animated backdrop, texture, and focus-aware dimming
- Custom dark themes tuned for long writing sessions

### File Workflow

- Local-folder workflow with a default writing directory
- Open, save, save as, create folder, delete file
- File browser drawer on the left
- Refresh support for files created outside the app
- Recent files support

### Document Modes

- `list` mode for structured markdown-based writing
- `text` mode for plain text documents
- Metadata editing for list documents
- Automatic filename suggestions for lists based on metadata/title

### Extras

- Weather in the status bar using the U.S. National Weather Service API
- Window controls for fill, restore, tile left, and tile right
- Simple startup chooser for creating a new list, new text file, or opening recent work

## List File Format

Writer supports a list-oriented markdown format with YAML front matter and a fenced text block.

Example:

```md
---
type: list
title: "Who:These:Belong:To:"
date: 2004-06-01
tags: ["guidance", "light", "voice"]
---

```text
Who:These:Belong:To:

She is here - in the space between - with
	each word holding on
	my hand / my heart
```
```

In `list` mode, the app treats metadata and body separately in the UI while preserving the file as markdown on disk.

## Themes

Writer currently ships with three built-in dark themes:

- `Deep Blue`
- `Slate`
- `Ember`

`Slate` is the default.

## Fonts

Included curated font options:

- `Palatino` (default)
- `Helvetica Neue`
- `Menlo`
- `Georgia`

## Keyboard Shortcuts

- `⌘N` New
- `⌘O` Open
- `⌘S` Save
- `⌘⇧S` Save As
- `⌘Q` Quit
- `⌘B` Bold
- `⌘I` Italic
- `⌘0` Reset formatting
- `⌘=` Increase font size
- `⌘-` Decrease font size
- `Tab` Insert indentation

## Project Structure

```text
lib/
  app.dart
  editor/
    editor_screen.dart
    editor_screen_widgets.dart
    editor_screen_dialogs.dart
    editor_document.dart
    editor_storage.dart
    editor_file_service.dart
    editor_browser.dart
    editor_config.dart
    editor_confirm.dart
    zen_text_controller.dart
  weather/
    weather_service.dart
    weather_controller.dart
  zen/
    zen_theme.dart
    noise_overlay.dart
tools/
  release.sh
test/
  editor_document_test.dart
  editor_storage_test.dart
  editor_browser_test.dart
```

## Development

### Requirements

- Flutter SDK with macOS desktop support enabled
- Xcode command line tools

### Run

```bash
flutter run -d macos
```

### Test

```bash
flutter test
```

### Release Build

```bash
flutter build macos --release
```

### Release Script

The repo includes a helper script for the common commit/build/deploy flow:

```bash
tools/release.sh --commit "Your commit message"
```

It can also skip parts of the flow:

```bash
tools/release.sh --skip-build
tools/release.sh --skip-deploy
```

## Local Data

Writer stores configuration in the user home directory:

- config: `~/.writer/config.json`

The app is designed around local files and local state rather than cloud-first syncing.

## Current Scope

Writer is intentionally opinionated. A few things it does not try to be:

- a full rich text editor
- a collaborative cloud editor
- a general file manager
- a browser-based writing app

That constraint is part of the design.

## Status

This is an active personal tool, not a polished commercial product. The codebase is evolving, but it already has unit coverage around core document and storage logic and a release workflow for shipping a local macOS build.

