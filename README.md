# Fetch TV Windows

A lightweight macOS utility that brings all open windows from external displays (such as a TV or secondary monitor) back onto your built-in MacBook display with a single click.

## Why?

When your MacBook is connected to a TV or external monitor—especially one that is powered off or on another input—apps can stay stranded off-screen. Launching **Fetch TV Windows** immediately moves every non-minimized window on external displays back to your MacBook's built-in screen, centered and gently cascaded so nothing gets lost, and exits cleanly with no background daemon or menu bar clutter.

## Features

- **One-click recovery:** Moves all visible windows from external displays onto the built-in MacBook display.
- **Fullscreen & video support:** Automatically exits fullscreen windows and browser tabs (such as YouTube) on external displays before bringing them back to your MacBook.
- **Smart sizing & cascading:** Clamps oversized windows to fit the built-in visible area (respecting the menu bar and Dock) and cascades multiple windows so all remain accessible.
- **Leaves MacBook windows untouched:** Windows already on the built-in display stay right where they are.
- **Zero background footprint:** Runs once (`LSUIElement`), raises moved windows, and exits immediately.
- **Universal Binary:** Native support for both Apple Silicon (`arm64`) and Intel (`x86_64`) Macs on macOS 13.0+.

## Installation

1. Download the latest `Fetch-TV-Windows-v*-macOS.zip` from the [Releases](https://github.com/TheOGDannbyBoy/fetch-tv-windows/releases) page.
2. Unzip it and drag **Fetch TV Windows.app** into your `/Applications` folder.
3. **First launch (Gatekeeper):** Because this app is ad-hoc signed rather than notarized with an Apple Developer ID, macOS may show a warning on first launch. To allow it:
   - Run this in Terminal:
     ```sh
     xattr -cr "/Applications/Fetch TV Windows.app"
     ```
   - Or **Right-click (or Control-click)** the app in Finder → **Open** → **Open**.
4. **Grant Accessibility permission:** On first run, macOS will prompt you to allow Accessibility access so the app can read and move window positions. Enable **Fetch TV Windows** in **System Settings → Privacy & Security → Accessibility**, then launch the app again.

> **Tip:** Put **Fetch TV Windows** in your Dock, Spotlight, or a keyboard launcher (like Raycast or Alfred) for instant one-click access whenever you disconnect from or turn off your TV.

## Build from Source

Requires macOS 13.0+ with Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/TheOGDannbyBoy/fetch-tv-windows.git
cd fetch-tv-windows
chmod +x build.sh
./build.sh
```

This compiles a Universal Binary (`arm64` + `x86_64`), assembles `Fetch TV Windows.app`, ad-hoc signs it, and outputs a release `.zip`.

## License

[MIT](LICENSE)
