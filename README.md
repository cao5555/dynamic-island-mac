# Dynamic Island for Mac

An iPhone-style Dynamic Island for the macOS desktop, written in Swift and SwiftUI. A black pill floats at the top of the screen and expands on hover to show what is happening: the song playing, timers, the stopwatch and Live Activities pushed by your own scripts.

Runs on Apple Silicon and Intel Macs with macOS 14 or later.

[中文说明](#中文说明)

## Screenshots

| Compact pill | Two activities | Expanded |
|---|---|---|
| ![Timer](Screenshots/compact-timer-zh.png) | ![Song and timer](Screenshots/compact-two-en.png) | ![Expanded panel](Screenshots/expanded-en.png) |

| Live Activities (Chinese) | Settings |
|---|---|
| ![Live Activities](Screenshots/expanded-zh.png) | ![Settings](Screenshots/settings-en.png) |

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

## 中文说明

一个 macOS 桌面版的 iPhone 灵动岛，Swift / SwiftUI 编写。屏幕顶部悬浮一个黑色药丸，鼠标移上去展开，显示正在播放、计时器、秒表，以及脚本推送的实时活动。支持 Apple Silicon 与 Intel 芯片，macOS 14 及以上。

**功能**

- **正在播放**：封面、歌名、歌手、进度，上一首 / 播放 / 下一首，支持音乐、Safari 等大多数播放器，另有音量滑块。
- **不上报曲目的播放器**：汽水音乐这类 Electron 应用不会向系统登记「正在播放」。灵动岛改为直接问 Core Audio 是哪个应用在出声，用它的图标显示出来，点一下即可切回应用，不再「各干各的」。
- **计时器**：一键快捷计时、进度环、暂停、加 1 分钟；结束时自动展开、提示音、系统通知。
- **秒表**：开始、暂停、计次。
- **实时活动**：脚本或快捷指令可推送带标题、副标题、进度、图标、颜色的活动，可更新、可移除。
- **蓝牙电量**：设备连接时短暂提示，并显示 AirPods 等设备的电量。
- **显示方式**：「固定在桌面上方」没有活动时也保留一个小药丸；「仅有活动时显示」没有活动时完全隐藏。
- **中 / 英切换**：可在设置或右键菜单中即时切换，也可跟随系统语言。
- **多显示器**：每块屏幕一个灵动岛，全屏应用时自动隐藏（可关闭）。

**安装**

1. 在 Releases 页面下载 `DynamicIsland-<版本>-universal-macos.dmg`（或 `.zip`）。
2. 把 **Dynamic Island** 拖到「应用程序」。
3. 首次打开会被 macOS 拦截（未经公证），请右键选择「打开」，或执行

   ```bash
   xattr -dr com.apple.quarantine "/Applications/Dynamic Island.app"
   ```

应用没有程序坞图标。鼠标悬停药丸即展开，右键打开菜单，再次打开应用即可进入设置。首次使用时系统会请求「媒体与 Apple Music」和「蓝牙」权限，两项功能需要授权。

**脚本接口**

在「终端」或「快捷指令」中用 `open` 命令调用，完整列表见上表，例如：

```bash
open "dynamicisland://timer?minutes=5&label=泡面"
open "dynamicisland://activity?id=dl&title=正在下载&message=45%25&progress=0.45"
open "dynamicisland://activity?id=dl&dismiss=1"
open "dynamicisland://visibility?mode=activeOnly"
open "dynamicisland://language?lang=zh"
```

**说明**

- 正在播放与蓝牙电量通过系统私有框架（`MediaRemote`、`IOBluetooth`）读取，在 macOS 27.3 上可用，但系统更新后可能失效；每次调用前都会校验接口，失效时该功能自动关闭。
- 来电与 FaceTime 无法显示，macOS 没有开放相关接口。
- 个人项目，非 Apple 官方产品。
