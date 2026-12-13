import AppKit
import Carbon
import SwiftUI

final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let store = NoteStore()
    let hotkeys = HotkeyManager.shared
    let uiState = PanelUIState()

    private var statusItem: NSStatusItem?
    private var panel: FloatingPanel?
    private var previousActiveApp: NSRunningApplication?
    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupEditMainMenu()
        setupMenuBar()
        setupFloatingPanel()
        setupHotkeys()
        setupLocalKeyMonitor()

        // 首次启动展示主面板方便确认与体验
        showPanel(focus: .search)
    }

    private func setupEditMainMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)

        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let img = NSImage(systemSymbolName: "pin.square.fill", accessibilityDescription: "PinNote")
            img?.isTemplate = true
            button.image = img
            button.toolTip = "PinNote 闪贴便签"
        }

        let menu = NSMenu()
        let openItem = NSMenuItem(title: "打开便签面板", action: #selector(handleMenuOpen), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let newItem = NSMenuItem(title: "新建空白便签", action: #selector(handleMenuNewNote), keyEquivalent: "n")
        newItem.target = self
        menu.addItem(newItem)

        let settingsItem = NSMenuItem(title: "快捷键与权限设置...", action: #selector(handleMenuSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 PinNote", action: #selector(handleMenuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        self.statusItem = item
    }

    @objc private func handleMenuOpen() {
        showPanel(focus: .search)
    }

    @objc private func handleMenuNewNote() {
        guard store.storageProblem == nil else {
            showPanel(focus: .search)
            return
        }
        _ = store.createBlankNote()
        showPanel(focus: .title)
    }

    @objc private func handleMenuSettings() {
        uiState.showSettings = true
        showPanel(focus: .search)
    }

    @objc private func handleMenuQuit() {
        NSApp.terminate(nil)
    }

    private func setupFloatingPanel() {
        let p = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 750, height: 500),
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        p.delegate = self

        let contentView = MainPanelView(
            store: store,
            hotkeys: hotkeys,
            uiState: uiState,
            onPasteItem: { [weak self] item, copyOnly in
                self?.performPaste(item: item, copyOnly: copyOnly)
            }
        )
        p.contentView = NSHostingView(rootView: contentView)
        self.panel = p
    }

    private func setupHotkeys() {
        hotkeys.onCaptureTriggered = { [weak self] in
            self?.captureSelectionFlow()
        }
        hotkeys.onToggleTriggered = { [weak self] in
            self?.togglePanel()
        }
    }

    private func setupLocalKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self else { return event }
            guard let panel = self.panel, panel.isVisible else { return event }
            // 如果正在录制自定义快捷键，直接放行给录制器
            guard !self.hotkeys.isSuspended else { return event }

            // 如果中文输入法正在拼音候选（markedText），绝不抢回车和上下键
            if let textView = panel.firstResponder as? NSTextView, textView.hasMarkedText() {
                return event
            }

            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let code = Int(event.keyCode)

            // 如果当前打开了「新建/编辑标签」或「设置」弹窗，优先只处理 Esc 关闭弹窗，其余按键（如回车提交标签）完全放行给弹窗
            if self.uiState.hasModalOverlay {
                if code == kVK_Escape {
                    withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                        self.uiState.tagModalMode = nil
                        self.uiState.showSettings = false
                    }
                    self.uiState.requestedFocus = .search
                    self.uiState.openToken = UUID()
                    return nil
                }
                return event
            }

            // Esc 关闭面板
            if code == kVK_Escape {
                self.hidePanel(restoreFocus: true)
                return nil
            }

            if self.store.storageProblem != nil { return event }

            // ⌘ + N 新建便签
            if flags == .command && code == kVK_ANSI_N {
                _ = self.store.createBlankNote()
                self.uiState.requestedFocus = .title
                self.uiState.openToken = UUID()
                return nil
            }

            // ⌘ + , 打开设置抽屉
            if flags == .command && code == kVK_ANSI_Comma {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    self.uiState.showSettings.toggle()
                }
                return nil
            }

            // ⌘ + 1 ~ ⌘ + 9 数字秒贴
            if flags == .command, let index = Self.numberShortcutIndex(for: code) {
                let items = self.store.filteredNotes
                if index < items.count {
                    self.performPaste(item: items[index], copyOnly: false)
                    return nil
                }
            }

            // ⌘ + Return 在任何焦点下直接粘贴当前选中便签
            if flags == .command && (code == kVK_Return || code == kVK_ANSI_KeypadEnter) {
                self.pasteCurrentlySelected()
                return nil
            }

            // 在搜索框（或未进入多行正文编辑）时，支持 ↑ / ↓ 切换和 Return 直接上屏
            if self.uiState.currentFocus != .content && flags.isEmpty {
                if code == kVK_UpArrow {
                    self.store.moveSelection(delta: -1)
                    return nil
                }
                if code == kVK_DownArrow {
                    self.store.moveSelection(delta: 1)
                    return nil
                }
                if code == kVK_Return || code == kVK_ANSI_KeypadEnter {
                    if self.uiState.currentFocus == .title {
                        self.uiState.requestedFocus = .search
                        self.uiState.openToken = UUID()
                    } else {
                        self.pasteCurrentlySelected()
                    }
                    return nil
                }
            }

            return event
        }
    }

    private static func numberShortcutIndex(for keyCode: Int) -> Int? {
        switch keyCode {
        case kVK_ANSI_1: return 0
        case kVK_ANSI_2: return 1
        case kVK_ANSI_3: return 2
        case kVK_ANSI_4: return 3
        case kVK_ANSI_5: return 4
        case kVK_ANSI_6: return 5
        case kVK_ANSI_7: return 6
        case kVK_ANSI_8: return 7
        case kVK_ANSI_9: return 8
        default: return nil
        }
    }

    func togglePanel() {
        if let panel = panel, panel.isVisible {
            hidePanel(restoreFocus: true)
        } else {
            showPanel(focus: .search)
        }
    }

    func showPanel(focus: PanelFocusField) {
        if let front = NSWorkspace.shared.frontmostApplication,
           front.bundleIdentifier != Bundle.main.bundleIdentifier {
            previousActiveApp = front
        }

        guard let panel = panel else { return }
        HUDToastController.shared.hideImmediately()

        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        if let screen = screen {
            let visible = screen.visibleFrame
            let size = panel.frame.size
            let x = visible.midX - size.width / 2
            let y = visible.midY - size.height / 2 + 45
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        uiState.requestedFocus = focus
        uiState.openToken = UUID()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func hidePanel(restoreFocus: Bool) {
        panel?.orderOut(nil)
        if restoreFocus, let prev = previousActiveApp, !prev.isTerminated {
            prev.activate()
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // 点击窗口外部自动优雅收起
        if !hotkeys.isSuspended {
            panel?.orderOut(nil)
        }
    }

    private func captureSelectionFlow() {
        guard store.storageProblem == nil else {
            showPanel(focus: .search)
            return
        }
        Task { @MainActor in
            if let front = NSWorkspace.shared.frontmostApplication,
               front.bundleIdentifier != Bundle.main.bundleIdentifier {
                previousActiveApp = front
            }

            let result = await AutomationService.captureSelectedText()
            switch result {
            case .success(let text):
                guard store.storageProblem == nil else {
                    showPanel(focus: .search)
                    return
                }
                let outcome = store.addCapturedText(text)
                guard store.storageProblem == nil else {
                    showPanel(focus: .search)
                    return
                }
                HUDToastController.shared.show(.saved(outcome.item, isDuplicate: outcome.isDuplicate)) { [weak self] item in
                    self?.store.selectedNoteID = item.id
                    self?.showPanel(focus: .title)
                }

            case .failure(.accessibilityDenied):
                HUDToastController.shared.show(
                    .warning(
                        title: "需要开启辅助功能权限",
                        subtitle: "请在系统设置 -> 隐私与安全性 -> 辅助功能 中勾选 PinNote",
                        showPermissionButton: true
                    )
                )

            case .failure(.noSelection):
                HUDToastController.shared.show(
                    .warning(
                        title: "未检测到选中的文字",
                        subtitle: "请先用鼠标划选一段文本，再按 \(hotkeys.captureBinding.displayString)",
                        showPermissionButton: false
                    )
                )
            }
        }
    }

    private func pasteCurrentlySelected() {
        let list = store.filteredNotes
        guard let selectedID = store.selectedNoteID,
              let item = list.first(where: { $0.id == selectedID }) ?? list.first else {
            return
        }
        performPaste(item: item, copyOnly: false)
    }

    private func performPaste(item: NoteItem, copyOnly: Bool) {
        let targetApp = previousActiveApp
        store.markUsed(id: item.id)
        panel?.orderOut(nil)

        Task { @MainActor in
            await AutomationService.pasteText(item.content, to: targetApp, copyOnly: copyOnly)
            if copyOnly {
                HUDToastController.shared.show(
                    .info(title: "已复制到剪贴板", subtitle: item.displayTitle)
                )
            } else if !AutomationService.isAccessibilityTrusted {
                HUDToastController.shared.show(
                    .warning(
                        title: "已复制（开启辅助功能后可自动粘贴上屏）",
                        subtitle: "点击右侧按钮在系统设置中勾选 PinNote",
                        showPermissionButton: true
                    )
                )
            }
        }
    }
}

@main
struct PinNoteMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
