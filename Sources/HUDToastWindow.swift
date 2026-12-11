import AppKit
import SwiftUI

enum ToastKind {
    case saved(NoteItem, isDuplicate: Bool)
    case warning(title: String, subtitle: String, showPermissionButton: Bool)
    case info(title: String, subtitle: String)
}

@MainActor
final class HUDToastController {
    static let shared = HUDToastController()

    private var panel: NSPanel?
    private var dismissTask: Task<Void, Never>?

    func show(_ kind: ToastKind, onEditNote: ((NoteItem) -> Void)? = nil) {
        dismissTask?.cancel()

        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 68),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            p.ignoresMouseEvents = false
            self.panel = p
        }

        guard let panel = panel else { return }

        let view = HUDToastView(
            kind: kind,
            onEditTapped: { [weak self] item in
                self?.hideImmediately()
                onEditNote?(item)
            },
            onOpenSettings: { [weak self] in
                self?.hideImmediately()
                AutomationService.openAccessibilitySettings()
            }
        )

        panel.contentView = NSHostingView(rootView: view)
        let fitting = panel.contentView?.fittingSize ?? NSSize(width: 420, height: 64)
        let width = min(max(fitting.width, 320), 480)
        let height = max(fitting.height, 58)

        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        if let screen = screen {
            let visible = screen.visibleFrame
            let x = visible.midX - width / 2
            let y = visible.maxY - height - 18
            panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        }

        panel.alphaValue = 0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 1
        }

        let durationNs: UInt64 = {
            switch kind {
            case .warning: return 4_000_000_000
            default: return 2_400_000_000
            }
        }()

        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: durationNs)
            guard !Task.isCancelled else { return }
            self?.fadeOut()
        }
    }

    func hideImmediately() {
        dismissTask?.cancel()
        panel?.orderOut(nil)
    }

    private func fadeOut() {
        guard let panel = panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                self?.panel?.orderOut(nil)
            }
        })
    }
}

private struct HUDToastView: View {
    let kind: ToastKind
    let onEditTapped: (NoteItem) -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            iconView

            VStack(alignment: .leading, spacing: 2) {
                Text(titleText)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(subtitleText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 6)

            actionButton
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThickMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
        )
        .padding(4)
    }

    @ViewBuilder
    private var iconView: some View {
        switch kind {
        case .saved(_, let isDuplicate):
            Image(systemName: isDuplicate ? "arrow.uturn.up.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(isDuplicate ? Color.blue : Color.green)
        case .warning:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color.orange)
        case .info:
            Image(systemName: "sparkles")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Color.accentColor)
        }
    }

    private var titleText: String {
        switch kind {
        case .saved(_, let isDuplicate):
            return isDuplicate ? "已在便签库中（已移至最前）" : "已存入便签"
        case .warning(let title, _, _):
            return title
        case .info(let title, _):
            return title
        }
    }

    private var subtitleText: String {
        switch kind {
        case .saved(let item, _):
            return item.previewSubtitle
        case .warning(_, let subtitle, _):
            return subtitle
        case .info(_, let subtitle):
            return subtitle
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        switch kind {
        case .saved(let item, _):
            Button {
                onEditTapped(item)
            } label: {
                Text("写备注")
                    .font(.system(size: 11.5, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                    .foregroundStyle(Color.accentColor)
            }
            .buttonStyle(.plain)

        case .warning(_, _, let showBtn) where showBtn:
            Button {
                onOpenSettings()
            } label: {
                Text("去开启")
                    .font(.system(size: 11.5, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.orange.opacity(0.2)))
                    .foregroundStyle(Color.orange)
            }
            .buttonStyle(.plain)

        default:
            EmptyView()
        }
    }
}
