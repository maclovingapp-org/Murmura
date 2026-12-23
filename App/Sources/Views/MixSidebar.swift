import MurmuraCore
import SwiftUI

/// The mixes: the six built in, then your own (drag to reorder). Each shows its colours as a swatch.
struct MixSidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @State private var dropTarget: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    sectionTitle("Mixes")
                    ForEach(model.builtInMixes) { mix in MixRow(mix: mix) }
                    sectionTitle("Your mixes").padding(.top, Space.l)
                    if model.userMixes.isEmpty {
                        Text("Mixes you make or save appear here.")
                            .type(.caption)
                            .foregroundStyle(Ink.text2)
                            .padding(.horizontal, Space.m)
                            .padding(.vertical, Space.xs)
                    }
                    ForEach(model.userMixes) { mix in
                        MixRow(mix: mix)
                            .overlay(alignment: .top) {
                                if dropTarget == mix.id { Rectangle().fill(Ink.focus).frame(height: 2).offset(y: -2) }
                            }
                            .draggable(mix.id)
                            .dropDestination(for: String.self) { items, _ in
                                guard let id = items.first else { return false }
                                model.moveUserMix(id, before: mix.id)
                                return true
                            } isTargeted: { dropTarget = $0 ? mix.id : (dropTarget == mix.id ? nil : dropTarget) }
                    }
                }
                .padding(.horizontal, Space.m)
                .padding(.top, 52)
                .padding(.bottom, Space.m)
            }
            Rectangle().fill(Ink.hairline).frame(height: 1)
            HStack {
                Button { model.newMix(undo: undo) } label: {
                    HStack(spacing: Space.xs + 2) { Glyph(.plus, size: 12); Text("New mix") }
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                .disabled(model.isReadOnly)
                .help(model.isReadOnly ? "These mixes were saved by a newer Murmura" : "Make a new, empty mix (⌘N)")
                Spacer()
            }
            .padding(.horizontal, Space.l)
            .frame(height: 56)
        }
        .background(Ink.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Mixes")
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .type(.caption)
            .foregroundStyle(Ink.text2)
            .padding(.horizontal, Space.m)
            .padding(.bottom, Space.xs)
            .accessibilityAddTraits(.isHeader)
    }
}

struct MixRow: View {
    let mix: Mix
    @Environment(AppModel.self) private var model
    @Environment(\.undoManager) private var undo
    @State private var hovering = false
    @State private var draftName = ""
    @FocusState private var fieldFocused: Bool

    private var isCurrent: Bool { model.current.id == mix.id }
    private var isRenaming: Bool { model.renamingID == mix.id }

    var body: some View {
        HStack(spacing: Space.m) {
            MixSwatch(mix: mix)
            if isRenaming {
                TextField("Name", text: $draftName)
                    .textFieldStyle(.plain)
                    .type(.mixName)
                    .foregroundStyle(Ink.text)
                    .focused($fieldFocused)
                    .onSubmit(commit)
                    .onExitCommand { model.renamingID = nil }
                    .onAppear { draftName = mix.name; fieldFocused = true }
                    .onChange(of: fieldFocused) { _, focused in if !focused { commit() } }
            } else {
                Text(mix.name)
                    .type(isCurrent ? .mixNameStrong : .mixName)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if mix.kind == .builtIn && model.library.isEdited(mix.id) {
                    Glyph(.pencil, size: 11).foregroundStyle(Ink.text2).help("Edited")
                }
            }
            Spacer(minLength: 0)
            if model.isPlaying && isCurrent {
                Glyph(.horizon, size: 12).foregroundStyle(Ink.text2).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Ink.text)
        .padding(.horizontal, Space.s)
        .frame(height: 40)
        .background(RoundedRectangle(cornerRadius: Radius.row, style: .continuous)
            .fill(isCurrent ? Ink.raised : (hovering ? Ink.raised.opacity(0.5) : .clear)))
        .overlay(alignment: .leading) {
            if isCurrent { Capsule().fill(Ink.sun).frame(width: 3, height: 22).offset(x: -Space.s + 1) }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(count: 2) { if mix.kind == .user && !model.isReadOnly { model.renamingID = mix.id } }
        .onTapGesture { model.select(mix.id) }
        .contextMenu { menu }
        .focusable(!isRenaming)
        .focusEffectDisabled()
        .focusRing(radius: Radius.row, inset: -1)
        .onKeyPress(.return) { model.select(mix.id); return .handled }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(mix.name)
        .accessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { model.select(mix.id) }
        .accessibilityAction(named: "Rename") { if mix.kind == .user { model.renamingID = mix.id } }
    }

    private var accessibilityValue: String {
        let sounds = mix.activeSounds.map { "\($0.name) \(LevelCurve.percent(mix.level($0.id)))" }
        return sounds.isEmpty ? "No sounds" : sounds.joined(separator: ", ")
    }

    @ViewBuilder private var menu: some View {
        Button("Play") { model.select(mix.id); model.play() }
        Button("Save as New Mix") { model.select(mix.id); model.saveAsNew(undo: undo) }.disabled(model.isReadOnly)
        if mix.kind == .user {
            Button("Rename…") { model.renamingID = mix.id }.disabled(model.isReadOnly)
            Divider()
            Button("Delete") { model.deleteMix(mix.id, undo: undo) }.disabled(model.isReadOnly)
        } else if model.library.isEdited(mix.id) {
            Divider()
            Button("Restore Original") { model.select(mix.id); model.restoreOriginal(undo: undo) }
        }
    }

    private func commit() {
        guard isRenaming else { return }
        model.rename(mix.id, to: draftName, undo: undo)
        model.renamingID = nil
    }
}
