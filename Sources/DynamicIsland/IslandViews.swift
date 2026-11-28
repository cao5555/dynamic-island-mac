import SwiftUI

// MARK: - Environment

private struct IslandEnvironmentModifier: ViewModifier {
    let services: AppServices
    func body(content: Content) -> some View {
        content
            .environmentObject(services.settings)
            .environmentObject(services.media)
            .environmentObject(services.timers)
            .environmentObject(services.activities)
            .environmentObject(services.bluetooth)
            .environmentObject(services.audio)
            .environmentObject(services.audioActivity)
    }
}

extension View {
    func islandEnvironment(_ services: AppServices) -> some View {
        modifier(IslandEnvironmentModifier(services: services))
    }
}

// MARK: - Root view: black pill with compact / expanded content

struct IslandRootView: View {
    @ObservedObject var model: IslandViewModel
    let geometry: IslandGeometry
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var media: MediaRemoteService
    @EnvironmentObject private var timers: TimerService
    @EnvironmentObject private var activities: ActivityStore
    @EnvironmentObject private var bluetooth: BluetoothService
    @EnvironmentObject private var audioActivity: AudioActivityService

    var body: some View {
        let items = Array(CompactItems.build(settings: settings, media: media, timers: timers,
                                             activities: activities, bluetooth: bluetooth,
                                             audioActivity: audioActivity).prefix(2))
        let expanded = model.isExpanded
        let layout = geometry.expandedLayout(
            settings: settings,
            metrics: ExpandedMetrics.current(media: media, timers: timers, activities: activities,
                                             audioActivity: audioActivity))
        let compact = IslandGeometry.compactSize(count: items.count, visibility: settings.visibility)
        let size = expanded ? layout.size : compact
        // Compact: a full capsule. Expanded: a rounded panel. The same shape type is used for
        // both states so the corner radius animates smoothly between them.
        let radius: CGFloat = expanded ? IslandGeometry.expandedCornerRadius : size.height / 2
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        // Only the active state is built, and each state is laid out at its own fixed size.
        // Keeping both states in one stack made the hidden panel push the shared width up to the
        // panel's minimum content width, which laid the compact content out wider than the pill
        // and clipped its icon and text at the capsule edges.
        ZStack {
            if expanded {
                ShelfView(model: model, geometry: geometry)
                    .frame(width: layout.size.width, height: layout.size.height, alignment: .top)
                    .transition(.opacity)
            } else {
                CompactView(items: items)
                    .frame(width: compact.width, height: compact.height)
                    .transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .background(shape.fill(.black))
        .overlay(shape.stroke(.white.opacity(expanded ? 0.14 : 0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(expanded ? 0.45 : 0.28), radius: expanded ? 22 : 10, y: expanded ? 10 : 4)
        // The pill floats below the top edge of the screen by the configured gap.
        .padding(.top, geometry.topInset)
        .frame(width: geometry.maxWidth, height: geometry.windowSize.height, alignment: .top)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: size)
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: expanded)
    }
}

// MARK: - Compact state

/// Compact pill content, laid out like the iPhone Dynamic Island: with one activity the icon sits at
/// the leading edge and the text at the trailing edge; with two activities each side gets one.
struct CompactView: View {
    let items: [CompactItem]

    var body: some View {
        Group {
            if items.count == 1 {
                HStack(spacing: 0) {
                    CompactIcon(item: items[0])
                    Spacer(minLength: 10)
                    CompactText(item: items[0], trailing: true)
                }
                .padding(.leading, 11)
                .padding(.trailing, 15)
            } else if items.count >= 2 {
                HStack(spacing: 0) {
                    HStack(spacing: 7) {
                        CompactIcon(item: items[0])
                        CompactText(item: items[0], trailing: false)
                    }
                    Spacer(minLength: 28)
                    HStack(spacing: 7) {
                        CompactText(item: items[1], trailing: true)
                        CompactIcon(item: items[1])
                    }
                }
                .padding(.leading, 11)
                .padding(.trailing, 11)
            } else {
                Circle().fill(.white.opacity(0.25)).frame(width: 4, height: 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        #if DEBUG
        .background(LayoutSizeProbe(tag: "compact-\(items.count)"))
        #endif
    }
}

struct CompactText: View {
    let item: CompactItem
    let trailing: Bool

    var body: some View {
        // A finished timer turns red instead of white.
        let main = item.isAlert ? item.tint : Color.white
        VStack(alignment: trailing ? .trailing : .leading, spacing: 0) {
            if item.style == .title {
                Text(item.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(main)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(main.opacity(0.65))
                }
            } else {
                if !item.title.isEmpty {
                    Text(item.title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(main.opacity(0.75))
                }
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(main)
                }
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
        .frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
    }
}

struct CompactIcon: View {
    let item: CompactItem

    var body: some View {
        ZStack {
            if let p = item.progress {
                ProgressRing(progress: p, tint: item.tint, size: 24, lineWidth: 2.5) {
                    Image(systemName: "timer")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(item.isAlert ? item.tint : .white)
                }
            } else if let icon = item.appIcon {
                Image(nsImage: icon).resizable().scaledToFit()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            } else if let art = item.artwork {
                Image(nsImage: art).resizable().scaledToFill()
                    .frame(width: 24, height: 24)
                    .clipShape(Circle())
            } else if item.isActive, case .nowPlaying = item.kind {
                EqualizerView(tint: .white)
            } else {
                Image(systemName: item.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(item.tint)
                    .frame(width: 24, height: 24)
            }
        }
        .frame(width: 24, height: 24)
    }
}

struct EqualizerView: View {
    let tint: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { i in
                    Capsule()
                        .fill(tint)
                        .frame(width: 2.5, height: 5 + 10 * abs(sin(t * 7 + Double(i) * 1.4)))
                }
            }
            .frame(height: 15)
        }
        .frame(width: 22, height: 22)
    }
}

// MARK: - Expanded state

struct ShelfView: View {
    @ObservedObject var model: IslandViewModel
    let geometry: IslandGeometry
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var media: MediaRemoteService
    @EnvironmentObject private var timers: TimerService
    @EnvironmentObject private var activities: ActivityStore
    @EnvironmentObject private var audioActivity: AudioActivityService

    var body: some View {
        // Visible rows and panel height come from the same calculation so content is never clipped.
        let layout = geometry.expandedLayout(
            settings: settings,
            metrics: ExpandedMetrics.current(media: media, timers: timers, activities: activities,
                                             audioActivity: audioActivity))
        let timerLimit = layout.timerCount
        let showStopwatch = layout.showStopwatch
        let customLimit = layout.customCount

        VStack(alignment: .leading, spacing: 0) {
            if media.info != nil {
                NowPlayingPanel()
                ShelfDivider()
            } else if audioActivity.activity != nil {
                ExternalPlaybackPanel()
                ShelfDivider()
            }
            if timerLimit > 0 || showStopwatch {
                VStack(spacing: 4) {
                    ForEach(timers.timers.prefix(timerLimit)) { t in
                        TimerRow(timer: t, now: timers.now)
                    }
                    if let sw = timers.stopwatch, showStopwatch {
                        StopwatchRow(stopwatch: sw, now: timers.now)
                    }
                }
                ShelfDivider()
            }
            if customLimit > 0 {
                VStack(spacing: 4) {
                    ForEach(activities.custom.prefix(customLimit)) { a in
                        CustomRow(activity: a)
                    }
                }
                ShelfDivider()
            }
            if timerLimit == 0 && !showStopwatch && customLimit == 0
                && media.info == nil && audioActivity.activity == nil {
                Text(L10n.t("island.empty"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.5))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 22)
            }
            Spacer(minLength: 0)
            ShelfBottomBar(model: model, geometry: geometry)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .clipped()
        #if DEBUG
        .background(LayoutSizeProbe(tag: "shelf"))
        #endif
    }
}

struct NowPlayingPanel: View {
    @EnvironmentObject private var media: MediaRemoteService

    var body: some View {
        let info = media.info
        let subtitle = (info?.artist.isEmpty == false ? info?.artist : nil) ?? media.appName ?? ""
        HStack(spacing: 12) {
            Button {
                media.openPlayer()
            } label: {
                ZStack {
                    if let art = media.artwork {
                        Image(nsImage: art).resizable().scaledToFill()
                    } else {
                        RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                        Image(systemName: "music.note")
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(info?.title ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(TimeFormat.clock(media.position)).monospacedDigit()
                    ProgressBar(progress: media.progress, tint: media.isPlaying ? .white : .white.opacity(0.5))
                    if let d = info?.duration, d > 0 {
                        Text(TimeFormat.clock(d)).monospacedDigit()
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.55))
                .frame(height: 12)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                IslandButton("backward.fill", size: 15, tint: .white.opacity(0.85)) { media.send(.previousTrack) }
                IslandButton(media.isPlaying ? "pause.fill" : "play.fill", size: 22) { media.send(.togglePlayPause) }
                    .frame(width: 36, height: 36)
                IslandButton("forward.fill", size: 15, tint: .white.opacity(0.85)) { media.send(.nextTrack) }
            }
        }
        .frame(height: 56)
    }
}

/// A player that is audible but publishes nothing to the system. Only the app can be shown: no
/// title, artwork or progress exists, and the player accepts no remote commands, so the row offers
/// a way back to the app instead of transport buttons.
struct ExternalPlaybackPanel: View {
    @EnvironmentObject private var audioActivity: AudioActivityService

    var body: some View {
        let activity = audioActivity.activity
        HStack(spacing: 12) {
            Button {
                audioActivity.openApp()
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.1))
                    if let icon = activity?.icon {
                        Image(nsImage: icon).resizable().scaledToFit()
                            .frame(width: 36, height: 36)
                    } else {
                        Image(systemName: "music.note")
                            .font(.system(size: 18))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                Text(activity?.appName ?? "")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    EqualizerView(tint: .white.opacity(0.9))
                        .scaleEffect(0.8, anchor: .leading)
                        .frame(width: 18, height: 14)
                    Text(L10n.t("media.external.detail"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                .frame(height: 14)
            }
            Spacer(minLength: 8)
            IslandChip(L10n.t("media.external.open")) { audioActivity.openApp() }
        }
        .frame(height: 56)
    }
}

struct TimerRow: View {
    @ObservedObject var timer: TimerItem
    let now: Date
    @EnvironmentObject private var timers: TimerService

    var body: some View {
        let tint: Color = timer.isFinished ? .red : .orange
        HStack(spacing: 10) {
            ProgressRing(progress: timer.progress(at: now), tint: tint, size: 30, lineWidth: 3) {
                Image(systemName: "timer")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(timer.label.isEmpty ? L10n.t("common.timer") : timer.label)
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Text(TimeFormat.clock(timer.timeLeft(at: now)))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(timer.isFinished ? tint : .white)
            }
            Spacer(minLength: 8)
            if timer.isFinished {
                IslandChip(L10n.t("island.dismiss"), tint: .red) { timers.cancel(timer) }
            } else {
                IslandChip(L10n.t("island.addMinute")) { timers.addMinute(timer) }
                IslandButton(timer.isPaused ? "play.fill" : "pause.fill", size: 13) { timers.toggle(timer) }
                IslandButton("xmark", size: 11, tint: .white.opacity(0.6)) { timers.cancel(timer) }
            }
        }
        .frame(height: 36)
    }
}

struct StopwatchRow: View {
    @ObservedObject var stopwatch: StopwatchItem
    let now: Date
    @EnvironmentObject private var timers: TimerService

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(.yellow, lineWidth: 3)
                Image(systemName: "stopwatch")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.yellow)
            }
            .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text(stopwatch.laps.isEmpty ? L10n.t("common.stopwatch") : L10n.t("island.laps", stopwatch.laps.count))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.6))
                    .lineLimit(1)
                Text(TimeFormat.clock(stopwatch.elapsed(at: now)))
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
            }
            Spacer(minLength: 8)
            IslandChip(stopwatch.isRunning ? L10n.t("common.pause") : L10n.t("common.resume"), tint: .yellow) {
                if stopwatch.isRunning { timers.stopStopwatch() } else { timers.startStopwatch() }
            }
            IslandChip(L10n.t("island.lap")) { stopwatch.lap(at: now) }
            IslandButton("xmark", size: 11, tint: .white.opacity(0.6)) { timers.dismissStopwatch() }
        }
        .frame(height: 36)
    }
}

struct CustomRow: View {
    let activity: CustomActivity
    @EnvironmentObject private var activities: ActivityStore

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: activity.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(activity.color)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(activity.color.opacity(0.22)))
            VStack(alignment: .leading, spacing: 2) {
                Text(activity.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if !activity.message.isEmpty {
                        Text(activity.message)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                    if let p = activity.progress {
                        ProgressBar(progress: p, tint: activity.color).frame(width: 80)
                    }
                }
                .frame(height: 12)
            }
            Spacer(minLength: 8)
            IslandButton("xmark", size: 11, tint: .white.opacity(0.6)) { activities.dismiss(id: activity.id) }
        }
        .frame(height: 36)
    }
}

struct ShelfBottomBar: View {
    @ObservedObject var model: IslandViewModel
    let geometry: IslandGeometry
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var timers: TimerService
    @EnvironmentObject private var bluetooth: BluetoothService
    @EnvironmentObject private var audio: SystemAudioService

    var body: some View {
        // Estimate how many quick chips fit at the expanded width (about 68pt per chip).
        // English labels are a little wider than Chinese ones, so reserve a bit more room.
        let width = min(settings.expandedWidth, geometry.maxWidth)
        let showVolume = audio.isAvailable && width >= 520
        let audioWidth: CGFloat = showVolume ? 129 : 0
        let batteryWidth: CGFloat = bluetooth.devices.isEmpty ? 0 : 131
        // Stopwatch chip + pin + close buttons take about 140pt.
        let usedByOthers: CGFloat = audioWidth + batteryWidth + 32 + 140 + 8
        let chipRoom: CGFloat = max(0, width - usedByOthers) / 72
        let chipLimit = max(1, min(6, Int(chipRoom)))

        HStack(spacing: 6) {
            if showVolume {
                Image(systemName: audio.isMuted || audio.volume < 0.02 ? "speaker.slash.fill"
                      : (audio.volume < 0.5 ? "speaker.fill" : "speaker.wave.2.fill"))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 16)
                Slider(value: Binding(get: { self.audio.volume }, set: { self.audio.setVolume($0) }), in: 0...1)
                    .controlSize(.small)
                    .tint(.white)
                    .frame(width: 88)
                VerticalDivider()
            }
            ForEach(settings.quickTimerMinutes.prefix(chipLimit), id: \.self) { m in
                IslandChip(symbol: "timer", title: TimeFormat.short(m * 60)) {
                    timers.startTimer(seconds: m * 60, label: "")
                }
            }
            if let sw = timers.stopwatch {
                IslandChip(symbol: "stopwatch", title: sw.isRunning ? L10n.t("common.pause") : L10n.t("common.resume"),
                           tint: .yellow) {
                    if sw.isRunning { timers.stopStopwatch() } else { timers.startStopwatch() }
                }
            } else {
                IslandChip(symbol: "stopwatch", title: L10n.t("common.stopwatch"), tint: .yellow) {
                    timers.startStopwatch()
                }
            }
            Spacer(minLength: 4)
            if let d = bluetooth.devices.first {
                BatteryChip(device: d)
            }
            IslandButton(model.isPinned ? "pin.fill" : "pin", size: 12,
                         tint: model.isPinned ? .yellow : .white.opacity(0.7)) { model.togglePin() }
            IslandButton("xmark", size: 11, tint: .white.opacity(0.7)) { model.collapse() }
        }
        .frame(height: 30)
    }
}

// MARK: - Small components

struct IslandButton: View {
    let symbol: String
    var size: CGFloat
    var tint: Color
    let action: () -> Void

    init(_ symbol: String, size: CGFloat = 14, tint: Color = .white, action: @escaping () -> Void) {
        self.symbol = symbol
        self.size = size
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
    }
}

struct IslandChip: View {
    var symbol: String? = nil
    let title: String
    var tint: Color = .white
    let action: () -> Void

    init(_ title: String, tint: Color = .white, action: @escaping () -> Void) {
        self.title = title
        self.tint = tint
        self.action = action
    }

    init(symbol: String, title: String, tint: Color = .white, action: @escaping () -> Void) {
        self.symbol = symbol
        self.title = title
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol {
                    Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                }
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Capsule().fill(.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

struct BatteryChip: View {
    let device: BTDevice

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: device.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.green)
            Text(device.name)
                .lineLimit(1)
                .frame(maxWidth: 90, alignment: .leading)
            Text(device.batteryText).monospacedDigit()
        }
        .font(.system(size: 11))
        .foregroundStyle(.white.opacity(0.85))
        .padding(.horizontal, 9)
        .frame(height: 24)
        .background(Capsule().fill(.white.opacity(0.08)))
    }
}

struct ProgressRing<Content: View>: View {
    let progress: Double
    let tint: Color
    let size: CGFloat
    let lineWidth: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            content
        }
        .frame(width: size, height: size)
    }
}

struct ProgressBar: View {
    let progress: Double
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.18))
                Capsule().fill(tint).frame(width: max(2, geo.size.width * CGFloat(min(1, max(0, progress)))))
            }
        }
        .frame(height: 3)
    }
}

struct ShelfDivider: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 0.5).padding(.vertical, 10)
    }
}

struct VerticalDivider: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(width: 0.5, height: 16).padding(.horizontal, 4)
    }
}
