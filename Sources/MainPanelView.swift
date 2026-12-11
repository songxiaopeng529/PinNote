import AppKit
import SwiftUI

enum PanelFocusField: Hashable {
    case search
    case title
    case content
}

@MainActor
final class PanelUIState: ObservableObject {
    @Published var openToken = UUID()
    @Published var requestedFocus: PanelFocusField = .search
    @Published var currentFocus: PanelFocusField? = .search
    @Published var showSettings: Bool = false
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .popover
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct MainPanelView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject var hotkeys: HotkeyManager
    @ObservedObject var uiState: PanelUIState

    let onPasteItem: (NoteItem, Bool) -> Void

    @FocusState private var focusedField: PanelFocusField?
    @State private var hoveredID: UUID? = nil

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                headerSearchBar
                Divider().opacity(0.45)

                categoryFilterBar
                Divider().opacity(0.4)

                HStack(spacing: 0) {
                    notesListColumn
                        .frame(width: 295)

                    Divider().opacity(0.4)

                    noteDetailColumn
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                Divider().opacity(0.45)
                footerBar
            }
            .blur(radius: uiState.showSettings ? 2.5 : 0)
            .allowsHitTesting(!uiState.showSettings)

            if uiState.showSettings {
                Color.black.opacity(0.18)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                            uiState.showSettings = false
                        }
                    }

                SettingsDrawerView(
                    hotkeys: hotkeys,
                    storageURL: store.storageURL,
                    onClose: {
                        withAnimation(.spring(response: 0.22, dampingFraction: 0.88)) {
                            uiState.showSettings = false
                        }
                    }
                )
                .frame(width: 580)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.regularMaterial)
                        .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
                )
                .transition(.scale(scale: 0.96).combined(with: .opacity))
            }
        }
        .frame(width: 750, height: 500)
        .background(VisualEffectBackground(material: .popover, blendingMode: .behindWindow))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .onChange(of: uiState.openToken) { _, _ in
            store.ensureValidSelection()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                focusedField = uiState.requestedFocus
            }
        }
        .onChange(of: focusedField) { _, newValue in
            uiState.currentFocus = newValue
        }
        .onChange(of: store.searchQuery) { _, _ in
            store.ensureValidSelection()
        }
        .onChange(of: store.filterCategory) { _, _ in
            store.ensureValidSelection()
        }
        .onChange(of: store.onlyPinned) { _, _ in
            store.ensureValidSelection()
        }
        .onAppear {
            store.ensureValidSelection()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                focusedField = uiState.requestedFocus
            }
        }
    }

    // MARK: - Top Search Bar

    private var headerSearchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("搜索便签标题、正文或标签...", text: $store.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 16, weight: .regular))
                .focused($focusedField, equals: .search)

            if !store.searchQuery.isEmpty {
                Button {
                    store.searchQuery = ""
                    focusedField = .search
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }

            Button {
                _ = store.createBlankNote()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    focusedField = .title
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("新建")
                        .font(.system(size: 12, weight: .medium))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("手动新建一条便签 (⌘N)")

            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    uiState.showSettings.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 12))
                    Text(hotkeys.captureBinding.displayString)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(uiState.showSettings ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06))
                )
                .foregroundStyle(uiState.showSettings ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help("点击自定义快捷键与系统设置")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    // MARK: - Filter Pills

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterPill(
                    title: "全部",
                    count: store.notes.count,
                    dotColor: nil,
                    isSelected: store.filterCategory == nil && !store.onlyPinned
                ) {
                    store.filterCategory = nil
                    store.onlyPinned = false
                }

                filterPill(
                    title: "📌 置顶",
                    count: store.notes.filter(\.isPinned).count,
                    dotColor: nil,
                    isSelected: store.onlyPinned
                ) {
                    store.onlyPinned.toggle()
                }

                Divider().frame(height: 14).padding(.horizontal, 2)

                ForEach(NoteCategory.allCases.filter { $0 != .slate }) { cat in
                    let cnt = store.notes.filter { $0.category == cat }.count
                    filterPill(
                        title: cat.rawValue,
                        count: cnt,
                        dotColor: cat.color,
                        isSelected: store.filterCategory == cat
                    ) {
                        if store.filterCategory == cat {
                            store.filterCategory = nil
                        } else {
                            store.filterCategory = cat
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
    }

    private func filterPill(
        title: String,
        count: Int,
        dotColor: Color?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let dot = dotColor {
                    Circle()
                        .fill(dot)
                        .frame(width: 7, height: 7)
                }
                Text(title)
                    .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.045))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 0.8)
            )
            .foregroundStyle(isSelected ? Color.accentColor : Color.primary.opacity(0.85))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Left Notes List

    private var notesListColumn: some View {
        let items = store.filteredNotes

        return Group {
            if items.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "note.text")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text(store.searchQuery.isEmpty ? "还没有便签" : "没有匹配的便签")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("选中任意文字按 \(hotkeys.captureBinding.displayString) 即可一键存入")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 5) {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                                noteRow(item: item, index: index)
                                    .id(item.id)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: store.selectedNoteID) { _, newID in
                        if let id = newID {
                            withAnimation(.easeOut(duration: 0.12)) {
                                proxy.scrollTo(id, anchor: .center)
                            }
                        }
                    }
                }
            }
        }
    }

    private func noteRow(item: NoteItem, index: Int) -> some View {
        let isSelected = (store.selectedNoteID == item.id)
        let isHovered = (hoveredID == item.id)
        let hasCustomTitle = !item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(item.category.color)
                .frame(width: 3.5, height: 32)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if item.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.orange)
                    }
                    Text(item.displayTitle)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }

                if hasCustomTitle {
                    Text(item.previewSubtitle.isEmpty ? "（空内容）" : item.previewSubtitle)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text(item.category.rawValue)
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 4)

            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(isSelected ? 0.12 : 0.05))
                    )
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(
                    isSelected
                        ? Color.accentColor.opacity(0.16)
                        : (isHovered ? Color.primary.opacity(0.05) : Color.clear)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isSelected ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            hoveredID = hovering ? item.id : nil
        }
        .onTapGesture(count: 2) {
            store.selectedNoteID = item.id
            onPasteItem(item, false)
        }
        .onTapGesture(count: 1) {
            store.selectedNoteID = item.id
        }
    }

    // MARK: - Right Sticky Note Detail / Editor

    private var noteDetailColumn: some View {
        Group {
            if let selectedID = store.selectedNoteID,
               let note = store.notes.first(where: { $0.id == selectedID }) {
                VStack(alignment: .leading, spacing: 10) {
                    // Sticky Note Top Toolbar
                    HStack(spacing: 7) {
                        ForEach(NoteCategory.allCases) { cat in
                            Button {
                                store.updateCategory(id: note.id, category: cat)
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(cat.color)
                                        .frame(width: 9, height: 9)
                                    if note.category == cat {
                                        Text(cat.rawValue)
                                            .font(.system(size: 10.5, weight: .medium))
                                    }
                                }
                                .padding(.horizontal, note.category == cat ? 8 : 5)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule()
                                        .fill(note.category == cat ? cat.color.opacity(0.18) : Color.primary.opacity(0.04))
                                )
                            }
                            .buttonStyle(.plain)
                            .help("分类：\(cat.rawValue)")
                        }

                        Spacer()

                        Button {
                            store.togglePin(id: note.id)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: note.isPinned ? "pin.fill" : "pin")
                                    .font(.system(size: 11))
                                Text(note.isPinned ? "已置顶" : "置顶")
                                    .font(.system(size: 11))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(note.isPinned ? Color.orange.opacity(0.18) : Color.primary.opacity(0.05))
                            )
                            .foregroundStyle(note.isPinned ? Color.orange : Color.secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.deleteNote(id: note.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 11.5))
                                .padding(6)
                                .background(Circle().fill(Color.primary.opacity(0.05)))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("删除这条便签")
                    }

                    // Title / Remark Input
                    HStack(spacing: 7) {
                        Image(systemName: "tag.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(note.category.color)

                        TextField(
                            "添加备注标题（方便搜索，粘贴时不会带出）...",
                            text: Binding(
                                get: { note.title },
                                set: { store.updateTitle(id: note.id, title: $0) }
                            )
                        )
                        .textFieldStyle(.plain)
                        .font(.system(size: 14, weight: .semibold))
                        .focused($focusedField, equals: .title)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(note.category.color.opacity(0.08))
                    )

                    // Content Body Editor
                    TextEditor(
                        text: Binding(
                            get: { note.content },
                            set: { store.updateContent(id: note.id, content: $0) }
                        )
                    )
                    .font(.system(size: 13, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor).opacity(0.45))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
                    )
                    .focused($focusedField, equals: .content)

                    // Card Actions
                    HStack {
                        Text("\(note.content.count) 字符")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)

                        Spacer()

                        Button {
                            onPasteItem(note, true)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                                Text("仅复制")
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            onPasteItem(note, false)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.turn.down.left")
                                    .font(.system(size: 11, weight: .bold))
                                Text("粘贴到当前窗口")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor)
                            )
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(.tertiary)
                    Text("选择左侧便签查看或编辑")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - Bottom Shortcut Legend

    private var footerBar: some View {
        HStack(spacing: 14) {
            shortcutHint(key: "↑↓", label: "选择")
            shortcutHint(key: "↩", label: "一键粘贴上屏")
            shortcutHint(key: "⌘1~9", label: "数字秒贴")
            shortcutHint(key: "⌘N", label: "新建便签")
            shortcutHint(key: "Esc", label: "收起")

            Spacer()

            Text("存入 \(hotkeys.captureBinding.displayString)  ·  唤起 \(hotkeys.toggleBinding.displayString)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.025))
    }

    private func shortcutHint(key: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                )
                .foregroundStyle(.secondary)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
    }
}
