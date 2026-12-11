import SwiftUI

enum TagModalMode: Equatable {
    case create(attachToNoteID: UUID?)
    case edit(TagItem)
}

struct TagEditorModalView: View {
    let mode: TagModalMode
    @ObservedObject var store: NoteStore
    let onClose: () -> Void

    @State private var name: String = ""
    @State private var selectedPalette: TagPalette = .blue
    @FocusState private var isNameFocused: Bool

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(isEditing ? "编辑标签" : "新建自定义标签", systemImage: "tag.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(selectedPalette.color)

                Spacer()

                Button {
                    onClose()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("标签名称")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Circle()
                        .fill(selectedPalette.color)
                        .frame(width: 10, height: 10)

                    TextField("例如：服务器 IP / SQL 模板 / 常用 Prompt...", text: $name)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13.5, weight: .medium))
                        .focused($isNameFocused)
                        .onSubmit {
                            submit()
                        }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor).opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(selectedPalette.color.opacity(0.45), lineWidth: 1)
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("选择配色")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(selectedPalette.label)
                        .font(.system(size: 11))
                        .foregroundStyle(selectedPalette.color)
                }

                HStack(spacing: 10) {
                    ForEach(TagPalette.allCases) { palette in
                        let isSelected = (selectedPalette == palette)
                        Button {
                            selectedPalette = palette
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(palette.color)
                                    .frame(width: 22, height: 22)

                                if isSelected {
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(0.75), lineWidth: 2)
                                        .frame(width: 28, height: 28)

                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                        .help(palette.label)
                    }
                }
            }

            Divider().opacity(0.4)

            HStack {
                if case .edit(let tag) = mode {
                    Button(role: .destructive) {
                        store.deleteTag(id: tag.id)
                        onClose()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 11))
                            Text("删除标签")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.red.opacity(0.12))
                        )
                        .foregroundStyle(Color.red)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    onClose()
                } label: {
                    Text("取消")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)

                Button {
                    submit()
                } label: {
                    Text(isEditing ? "保存修改" : "创建标签")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(canSubmit ? selectedPalette.color : Color.gray.opacity(0.35))
                        )
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(!canSubmit)
            }
        }
        .padding(16)
        .onAppear {
            switch mode {
            case .create:
                name = ""
                let usedCount = store.tags.count
                let allPalettes = TagPalette.allCases
                selectedPalette = allPalettes[usedCount % allPalettes.count]
            case .edit(let tag):
                name = tag.name
                selectedPalette = tag.palette
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                isNameFocused = true
            }
        }
    }

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func submit() {
        guard canSubmit else { return }
        switch mode {
        case .create(let attachNoteID):
            store.createTag(name: name, palette: selectedPalette, attachToNoteID: attachNoteID)
        case .edit(let tag):
            store.updateTag(id: tag.id, name: name, palette: selectedPalette)
        }
        onClose()
    }
}
