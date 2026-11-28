import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var media: MediaRemoteService
    @EnvironmentObject private var bluetooth: BluetoothService
    @EnvironmentObject private var audio: SystemAudioService

    var body: some View {
        Form {
            Section(L10n.t("settings.appearance")) {
                VStack(alignment: .leading, spacing: 6) {
                    Picker(L10n.t("settings.visibility"), selection: $settings.visibility) {
                        ForEach(VisibilityMode.allCases) { mode in
                            Text(L10n.t(mode.titleKey)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    Text(L10n.t(settings.visibility.detailKey))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(L10n.t("settings.expandedWidth"))
                    Slider(value: $settings.expandedWidth, in: 440...900, step: 20)
                    Text("\(Int(settings.expandedWidth)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                }
                HStack {
                    Text(L10n.t("settings.topInset"))
                    Slider(value: $settings.topInset, in: 0...160, step: 2)
                    Text(settings.topInset > 0 ? "\(Int(settings.topInset)) pt" : L10n.t("settings.topInset.auto"))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 64, alignment: .trailing)
                }
            }

            Section(L10n.t("settings.behavior")) {
                Toggle(L10n.t("settings.allDisplays"), isOn: $settings.allDisplays)
                Toggle(L10n.t("settings.showInFullScreen"), isOn: $settings.showInFullScreen)
                Toggle(L10n.t("settings.peekOnFinish"), isOn: $settings.peekOnFinish)
            }

            Section(L10n.t("settings.timers")) {
                TextField(L10n.t("settings.quickTimers"), text: $settings.quickTimers)
                Toggle(L10n.t("settings.soundOnFinish"), isOn: $settings.soundOnFinish)
                Toggle(L10n.t("settings.notifyOnFinish"), isOn: notificationBinding)
            }

            Section(L10n.t("settings.general")) {
                Picker(L10n.t("settings.language"), selection: $settings.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(L10n.t(language.titleKey)).tag(language)
                    }
                }
                Toggle(L10n.t("settings.launchAtLogin"), isOn: $settings.launchAtLogin)
            }

            Section(L10n.t("settings.permissions")) {
                statusRow(L10n.t("status.media"), media.statusMessage ?? L10n.t("status.bluetooth.connected"))
                let devices = bluetooth.devices.map { "\($0.name) \($0.batteryText)" }
                statusRow(L10n.t("status.bluetooth"),
                          devices.isEmpty ? L10n.t("status.bluetooth.none") : devices.joined(separator: ", "))
                statusRow(L10n.t("status.audio"),
                          audio.isAvailable ? L10n.t("status.audio.available") : L10n.t("status.audio.unavailable"))
                Text(L10n.t("status.permissionHint"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button(L10n.t("status.openPrivacy")) {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }

            Section(L10n.t("settings.scripts")) {
                ScriptHelp()
            }
        }
        .formStyle(.grouped)
        .tint(.accentColor)
        .frame(width: 600, height: 760)
        .alert(L10n.t("settings.alertTitle"), isPresented: Binding(
            get: { settings.statusMessage != nil },
            set: { if !$0 { settings.statusMessage = nil } }
        )) {
            Button(L10n.t("common.ok")) {}
        } message: {
            Text(settings.statusMessage ?? "")
        }
    }

    private var notificationBinding: Binding<Bool> {
        Binding(
            get: { settings.notifyOnFinish },
            set: { on in
                if on {
                    AppServices.shared.requestNotificationPermission { granted in
                        settings.notifyOnFinish = granted
                        if !granted { settings.statusMessage = L10n.t("settings.notifyDenied") }
                    }
                } else {
                    settings.notifyOnFinish = false
                }
            }
        )
    }

    private func statusRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).frame(width: 110, alignment: .leading)
            Text(value).foregroundStyle(.secondary).textSelection(.enabled)
        }
    }
}

private struct ScriptHelp: View {
    private var lines: [(String, String)] {
        [
            (L10n.t("scripts.timer"), "open \"dynamicisland://timer?minutes=5&label=Noodles\""),
            (L10n.t("scripts.stopwatch"), "open \"dynamicisland://stopwatch?action=start\""),
            (L10n.t("scripts.activity"), "open \"dynamicisland://activity?id=dl&title=Downloading&message=45%25&progress=0.45\""),
            (L10n.t("scripts.progress"), "open \"dynamicisland://activity?id=dl&progress=0.9\""),
            (L10n.t("scripts.dismiss"), "open \"dynamicisland://activity?id=dl&dismiss=1\""),
            (L10n.t("scripts.media"), "open \"dynamicisland://nowplaying?action=next\""),
            (L10n.t("scripts.toggle"), "open \"dynamicisland://show\"   /   open \"dynamicisland://hide\""),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("scripts.intro"))
                .font(.callout)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                HStack(spacing: 8) {
                    Text(line.0)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .frame(width: 96, alignment: .leading)
                    Text(line.1)
                        .font(.system(size: 11, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    Button(L10n.t("scripts.copy")) {
                        let cmd = line.1.components(separatedBy: "   /   ").first ?? line.1
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(cmd, forType: .string)
                    }
                    .controlSize(.small)
                }
            }
            Text(L10n.t("scripts.params"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
