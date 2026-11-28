# Dynamic Island for Mac

An iPhone-style Dynamic Island for the macOS desktop, written in Swift and SwiftUI. A black pill floats at the top of the screen and expands on hover to show what is happening: the song playing, timers, the stopwatch and Live Activities pushed by your own scripts.

Runs on Apple Silicon and Intel Macs with macOS 14 or later.

## Screenshots

| Compact — now playing | Compact — timer | Two activities |
|---|---|---|
| ![Now playing](Screenshots/compact-playing.png) | ![Timer](Screenshots/compact-timer.png) | ![Song and timer](Screenshots/compact-two.png) |

| Expanded | Live Activities |
|---|---|
| ![Expanded panel](Screenshots/expanded.png) | ![Live Activities](Screenshots/live-activities.png) |

![Settings](Screenshots/settings.png)

## Features

- **Now Playing** — artwork, title, artist and progress for whatever the system is playing, with previous / play / next controls that work with Music, Safari and most other players, plus an output volume slider.
- **Players that stay off the record** — some apps never register a Now Playing session with macOS (Electron-based ones such as Soda Music). The island asks Core Audio which app is actually outputting sound and shows that app, icon and all, so those players no longer play unnoticed. One click brings the player back to the front.
- **Timers** — quick one-click timers, a progress ring, pause and "+1 min". When a timer finishes the island expands, plays a sound and can post a notification.
- **Stopwatch** — start, pause and lap.
- **Live Activities** — any script or Shortcut can push an activity with a title, message, progress bar, SF Symbol and color; it can be updated or dismissed later.
- **Bluetooth battery** — shows a brief "connected" banner and the battery of connected devices such as AirPods.
- **Two ways to show** — *Always on Desktop* keeps a small pill at the top of the screen even when nothing is happening; *Only When Active* hides the island completely until an activity starts.
- **Chinese / English** — switch at runtime from Settings or the context menu, or follow the system language.
- **Multiple displays** — one island per screen, hidden automatically over full-screen apps (optional).

## Install

1. Download `DynamicIsland-<version>-universal-macos.dmg` (or the `.zip`) from the [Releases](../../releases) page.
2. Drag **Dynamic Island** to **Applications**.
3. The first time, macOS blocks the app because it is not notarized. Right-click it and choose **Open**, or run

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Dynamic Island.app"
   ```

The app has no Dock icon. Hover the pill to expand it, right-click it for the menu, and open the app again (for example from Finder) to show Settings. To start it at login, turn on **Open at login** in Settings.

The first time the app reads Now Playing or Bluetooth, macOS asks for permission to access *Media & Apple Music* and *Bluetooth*. Both are needed for those features.

## URL scheme

Use `open` in Terminal or a Shortcut to drive the island.

| Action | Command |
|---|---|
| Start a timer | `open "dynamicisland://timer?minutes=5&label=Noodles"` |
| Cancel all timers | `open "dynamicisland://timer?dismiss=1"` |
| Stopwatch start / pause / reset | `open "dynamicisland://stopwatch?action=start"` |
| Post a Live Activity | `open "dynamicisland://activity?id=dl&title=Downloading&message=45%25&progress=0.45"` |
| Update its progress | `open "dynamicisland://activity?id=dl&progress=0.9"` |
| Dismiss it | `open "dynamicisland://activity?id=dl&dismiss=1"` |
| Media control | `open "dynamicisland://nowplaying?action=next"` (`play`, `pause`, `toggle`, `previous`) |
| Show expanded / collapse | `open "dynamicisland://show?duration=30"` / `open "dynamicisland://hide"` |
| Visibility | `open "dynamicisland://visibility?mode=always"` (`always`, `activeOnly`) |
| Language | `open "dynamicisland://language?lang=zh"` (`system`, `zh`, `en`) |

Activity parameters: `title`, `message` (subtitle), `progress` (0–1), `symbol` (SF Symbol name), `color` (a color name or `#RRGGBB`), `duration` (seconds before it disappears by itself). Reusing the same `id` updates an existing activity.

## Build from source

Requires Xcode or the Command Line Tools with Swift 5.10 or later. No Xcode project is needed; the app is a Swift package.

```bash
git clone https://github.com/cao5555/dynamic-island-mac.git
cd dynamic-island-mac
./build.sh              # Universal (arm64 + x86_64) app in dist/
./build.sh install      # ... and install to /Applications
./build.sh archive      # ... and write zip + dmg to dist/release/
swift build && ./.build/out/Products/Debug/DynamicIsland --preview /tmp/shots   # render UI previews
```

## Notes and limitations

- Now Playing and Bluetooth battery levels are read through the private frameworks `MediaRemote` and `IOBluetooth`. They work on macOS 27.3 but are not documented, so a future macOS update may break them; the app checks every entry point before calling it and degrades gracefully.
- Phone calls and FaceTime cannot be shown: macOS offers no API for them.
- This is a hobby project, not an official Apple product. "Dynamic Island" is a trademark of Apple Inc.
