import AppKit
import ApplicationServices
import Carbon
import Foundation

@MainActor
enum AutomationService {
    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func promptAccessibilityIfNeeded() -> Bool {
        let promptKey = "AXTrustedCheckOptionPrompt" as CFString
        let options = [promptKey: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private struct PasteboardSnapshot {
        let items: [[NSPasteboard.PasteboardType: Data]]
    }

    private static func snapshotPasteboard() -> PasteboardSnapshot {
        let pb = NSPasteboard.general
        var savedItems: [[NSPasteboard.PasteboardType: Data]] = []
        for item in pb.pasteboardItems ?? [] {
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            if !dict.isEmpty {
                savedItems.append(dict)
            }
        }
        return PasteboardSnapshot(items: savedItems)
    }

    private static func restorePasteboard(_ snapshot: PasteboardSnapshot) {
        let pb = NSPasteboard.general
        pb.clearContents()
        guard !snapshot.items.isEmpty else { return }
        var newItems: [NSPasteboardItem] = []
        for itemDict in snapshot.items {
            let pbItem = NSPasteboardItem()
            for (type, data) in itemDict {
                pbItem.setData(data, forType: type)
            }
            newItems.append(pbItem)
        }
        pb.writeObjects(newItems)
    }

    static func captureSelectedText() async -> Result<String, CaptureError> {
        guard isAccessibilityTrusted else {
            _ = promptAccessibilityIfNeeded()
            return .failure(.accessibilityDenied)
        }

        // 等待物理修饰键松开（最长 280ms），确保不会与当前按下的快捷键叠加
        for _ in 0..<18 {
            let flags = CGEventSource.flagsState(.hidSystemState)
            let activeMods: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
            if flags.intersection(activeMods).isEmpty {
                break
            }
            try? await Task.sleep(nanoseconds: 15_000_000)
        }

        let pb = NSPasteboard.general
        let snapshot = snapshotPasteboard()
        pb.clearContents()
        let beforeCount = pb.changeCount

        // 使用独立 privateState 发送干净的 ⌘C，彻底隔离物理键盘状态
        let source = CGEventSource(stateID: .privateState)
        let keyC = CGKeyCode(kVK_ANSI_C)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyC, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: keyC, keyDown: false) {
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }

        var capturedText: String? = nil
        for _ in 0..<24 {
            try? await Task.sleep(nanoseconds: 15_000_000)
            if pb.changeCount != beforeCount {
                capturedText = pb.string(forType: .string)
                break
            }
        }

        // 还原原本系统剪贴板，完全不污染日常复制
        restorePasteboard(snapshot)

        guard let text = capturedText?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            return .failure(.noSelection)
        }
        return .success(text)
    }

    static func pasteText(_ text: String, to targetApp: NSRunningApplication?, copyOnly: Bool = false) async {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)

        guard !copyOnly else { return }

        if let app = targetApp, !app.isTerminated {
            app.activate()
        }

        // 给目标窗口 85ms 恢复焦点
        try? await Task.sleep(nanoseconds: 85_000_000)

        guard isAccessibilityTrusted else {
            _ = promptAccessibilityIfNeeded()
            return
        }

        let source = CGEventSource(stateID: .privateState)
        let keyV = CGKeyCode(kVK_ANSI_V)
        if let down = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: true),
           let up = CGEvent(keyboardEventSource: source, virtualKey: keyV, keyDown: false) {
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
    }

    enum CaptureError: Error {
        case accessibilityDenied
        case noSelection
    }
}
