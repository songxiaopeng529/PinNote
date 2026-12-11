import AppKit
import Carbon
import ServiceManagement
import SwiftUI

struct SettingsDrawerView: View {
    @ObservedObject var hotkeys: HotkeyManager
    let storageURL: URL
    let onClose: () -> Void

    @State private var recordingTarget: RecordingTarget? = nil
    @State private var isTrusted: Bool = AutomationService.isAccessibilityTrusted
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)
    @State private var keyMonitor: Any? = nil

    enum RecordingTarget {
        case capture
        case toggle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("快捷键与系统设置", systemImage: "slider.horizontal.3")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button("恢复默认 (⌥⇧C / ⌥⇧V)") {
                    stopRecording()
                    hotkeys.resetDefaults()
                }
                .buttonStyle(.plain)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

                Button {
                    stopRecording()
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                shortcutCard(
                    title: "选中文字存入便签",
                    subtitle: "系统级拦截，不会触发浏览器控制台",
                    bindingText: hotkeys.captureBinding.displayString,
                    isRecording: recordingTarget == .capture
                ) {
                    toggleRecording(.capture)
                }

                shortcutCard(
                    title: "唤起 / 隐藏便签面板",
                    subtitle: "随时弹出搜索并回车一键上屏",
                    bindingText: hotkeys.toggleBinding.displayString,
                    isRecording: recordingTarget == .toggle
                ) {
                    toggleRecording(.toggle)
                }
            }

            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(isTrusted ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(isTrusted ? "辅助功能权限：已开启" : "辅助功能权限：未开启（抓取与自动粘贴必需）")
                        .font(.system(size: 11.5))
                        .foregroundStyle(isTrusted ? Color.secondary : Color.orange)

                    if !isTrusted {
                        Button("打开系统设置") {
                            AutomationService.openAccessibilitySettings()
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .buttonStyle(.link)
                    }

                    Button {
                        isTrusted = AutomationService.isAccessibilityTrusted
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("刷新权限状态")
                }

                Spacer()

                Toggle("开机自启", isOn: $launchAtLogin)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .font(.system(size: 11.5))
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                        } catch {
                            launchAtLogin = (SMAppService.mainApp.status == .enabled)
                        }
                    }

                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([storageURL])
                } label: {
                    Label("本地数据文件", systemImage: "folder")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.045))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .onAppear {
            isTrusted = AutomationService.isAccessibilityTrusted
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func shortcutCard(
        title: String,
        subtitle: String,
        bindingText: String,
        isRecording: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: action) {
                Text(isRecording ? "请按键..." : bindingText)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isRecording ? Color.accentColor : Color.primary.opacity(0.09))
                    )
                    .foregroundStyle(isRecording ? Color.white : Color.primary)
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.55))
        )
    }

    private func toggleRecording(_ target: RecordingTarget) {
        if recordingTarget == target {
            stopRecording()
            return
        }
        stopRecording()
        recordingTarget = target
        hotkeys.suspend()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stopRecording()
                return nil
            }
            if let binding = HotkeyBinding.from(event: event) {
                switch target {
                case .capture:
                    hotkeys.captureBinding = binding
                case .toggle:
                    hotkeys.toggleBinding = binding
                }
                stopRecording()
                return nil
            }
            return nil
        }
    }

    private func stopRecording() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        if recordingTarget != nil {
            recordingTarget = nil
            hotkeys.resume()
        }
    }
}
