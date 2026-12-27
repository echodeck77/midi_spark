import SwiftUI

/// PRESETS v1 (§3) — the browser sheet, opened from the preset button (right of the logo). SAVE AS on top (the
/// app's first text input), then the user list: tap a name to LOAD (one undoable step), the trash to DELETE.
/// Factory presets (DEFAULT arc + the relocated curriculum) + live transient-load previews are later increments.
struct PresetBrowser: View {
    let presets: [String]
    var factory: [String] = []                  // §3 read-only factory presets (DEFAULT + the curriculum)
    let current: String
    let onSave: (String) -> Void
    let onLoad: (String) -> Void
    var onLoadFactory: (String) -> Void = { _ in }
    var onNew: (() -> Void)? = nil              // PRESET NEW (2026-12-13): the top FACTORY row — load the empty starting session
    let onDelete: (String) -> Void
    let onClose: () -> Void
    /// FOURFOLD MINI §7.4: the size of the phone's page, which the card fills (`euclideousPhoneLoad`); nil is Fourfold's centred card over the dimmed page.
    var phone: CGSize? = nil
    /// …and which of the user presets are DRUM: greyed, and a tap does nothing (§2.6, Paul 2026-12-25).
    var drum: Set<String> = []

    @State private var newName = ""
    @State private var confirmDelete: String? = nil
    @State private var confirmOverwrite = false   // SAVE onto an existing name arms an OVERWRITE? confirm (no silent clobber)

    private var ink: Color { phone == nil ? .white : .fourfoldThemed(dark: 0xFFFFFF, light: 0x15171C) }   // the phone's page reads in light mode too (§8.4)
    private let cyan = UI.cyan
    private let amber = UI.amber
    private var trimmed: String { newName.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        if let phone {
            card.padding(12)
                .frame(width: phone.width, height: phone.height)
                .background(ground(12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(ink.opacity(0.1)))
                .onTapGesture { confirmDelete = nil }
                .accessibilityElement(children: .contain).accessibilityLabel("Presets")
        } else {
            ZStack {
                Color.black.opacity(0.82).ignoresSafeArea().onTapGesture { onClose() }
                card.padding(20)
                    .frame(maxWidth: 460, maxHeight: 520)
                    .background(ground(14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(ink.opacity(0.1)))
                    .padding(20)
                    .onTapGesture { confirmDelete = nil }   // tapping the sheet body cancels a pending delete
            }
        }
    }
    /// The phone's prompt is one word, and a prompt is no name for VoiceOver: there the field has one of its own.
    @ViewBuilder private var nameField: some View {
        let field = TextField("", text: $newName, prompt: Text(phone == nil ? "name this preset…" : "NAME").foregroundColor(ink.opacity(0.3)))
        if phone == nil { field } else { field.accessibilityLabel("Preset name") }
    }
    private func ground(_ radius: CGFloat) -> some View { RoundedRectangle(cornerRadius: radius).fill(Color.fourfoldThemed(red: 0.10, green: 0.11, blue: 0.13)) }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("PRESETS").font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundColor(ink.opacity(0.9))
                Spacer()
                Text("✕").font(.system(size: 18, weight: .heavy)).foregroundColor(ink.opacity(0.7))
                    .frame(width: phone == nil ? nil : 44, height: phone == nil ? nil : 44)   // the phone's: a finger's, the mark where it was
                    .contentShape(Rectangle()).onTapGesture { onClose() }
                    .accessibilityLabel("Close presets").accessibilityAddTraits(.isButton)   // a bare "✕" text with a tap gesture read as neither
                    .padding(phone == nil ? 0 : -11)
            }
            .padding(.bottom, 12)

            // SAVE AS — the whole document, under a name (overwrites a same-named user preset)
            HStack(spacing: 8) {
                nameField
                    .font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(ink)
                    .textInputAutocapitalization(.words).autocorrectionDisabled()
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .background(RoundedRectangle(cornerRadius: 6).fill(ink.opacity(0.08)))
                    .onChange(of: newName) { _ in confirmOverwrite = false }   // editing the name disarms the overwrite confirm
                Text(confirmOverwrite ? "OVERWRITE?" : "SAVE").font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .foregroundColor(trimmed.isEmpty ? ink.opacity(0.3) : .black)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(trimmed.isEmpty ? ink.opacity(0.08) : (confirmOverwrite ? UI.red : amber)))
                    .contentShape(Rectangle())
                    .accessibilityLabel(confirmOverwrite ? "Overwrite preset" : "Save preset").accessibilityAddTraits(.isButton)
                    .onTapGesture {
                        guard !trimmed.isEmpty else { return }
                        if !confirmOverwrite && PresetStore.exists(trimmed) { confirmOverwrite = true; return }   // first tap on an existing name arms the confirm
                        onSave(trimmed); newName = ""; confirmOverwrite = false
                    }
            }
            .padding(.bottom, 12)
            Divider().overlay(ink.opacity(0.12)).padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    if !factory.isEmpty || onNew != nil {
                        sectionHeader("FACTORY")
                        if let onNew { newRow(onNew) }
                        ForEach(factory, id: \.self) { factoryRow($0) }
                    }
                    sectionHeader("YOUR PRESETS")
                    if presets.isEmpty {
                        Text(phone == nil ? "None yet — name the current state above and SAVE it." : "NONE")
                            .font(.system(size: 11, design: .monospaced)).foregroundColor(ink.opacity(0.35))
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
                    } else {
                        ForEach(presets, id: \.self) { row($0) }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func sectionHeader(_ t: String) -> some View {
        Text(t).font(.system(size: 9, weight: .heavy, design: .monospaced)).foregroundColor(ink.opacity(0.45)).tracking(1.5)
            .padding(.top, 6).padding(.bottom, 2)
    }
    // PRESET NEW (2026-12-13): the empty starting session — tap to load it (one undo step). An action, never "current".
    private func newRow(_ action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Text("NEW").font(.system(size: 12, weight: .heavy, design: .monospaced)).foregroundColor(ink.opacity(0.95))
            Text(phone == nil ? "empty session" : "").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundColor(ink.opacity(0.4))
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "plus").font(.system(size: 10, weight: .bold)).foregroundColor(ink.opacity(0.45))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(ink.opacity(0.03)))
        .contentShape(Rectangle()).onTapGesture { action() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("New, empty session").accessibilityAddTraits(.isButton)
    }
    // §3 a read-only factory preset — tap to LOAD; no rename/overwrite/delete (a lock marks it).
    private func factoryRow(_ name: String) -> some View {
        let isCurrent = name == current
        return HStack(spacing: 10) {
            Text(name).font(.system(size: 12, weight: isCurrent ? .heavy : .semibold, design: .monospaced))
                .foregroundColor(isCurrent ? amber : ink.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "lock.fill").font(.system(size: 9)).foregroundColor(ink.opacity(0.3))
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(ink.opacity(isCurrent ? 0.08 : 0.03)))
        .contentShape(Rectangle()).onTapGesture { onLoadFactory(name) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), factory preset").accessibilityAddTraits(.isButton).accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
    private func row(_ name: String) -> some View {
        let isCurrent = name == current
        let arming = confirmDelete == name
        return HStack(spacing: 10) {
            if drum.contains(name) { drumName(name) } else {
                Text(name).font(.system(size: 12, weight: isCurrent ? .heavy : .semibold, design: .monospaced))
                    .foregroundColor(isCurrent ? cyan : ink.opacity(0.85))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { onLoad(name) }
                    .accessibilityLabel(name).accessibilityAddTraits(.isButton).accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
            Text(arming ? "DELETE?" : "🗑")
                .font(.system(size: arming ? 9 : 12, weight: .heavy, design: .monospaced))
                .foregroundColor(arming ? .black : ink.opacity(0.5))
                .padding(.horizontal, arming ? 6 : 4).padding(.vertical, arming ? 3 : 0)
                .background(RoundedRectangle(cornerRadius: 4).fill(arming ? UI.red : .clear))
                .contentShape(Rectangle().inset(by: phone == nil ? 0 : -8))   // the phone's reaches to the row's edges: beside it, the name loads the preset
                .onTapGesture { if arming { onDelete(name); confirmDelete = nil } else { confirmDelete = name } }
                .accessibilityLabel(arming ? "Confirm delete \(name)" : "Delete \(name)").accessibilityAddTraits(.isButton)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(ink.opacity(isCurrent ? 0.08 : 0.03)))
    }
    /// FOURFOLD MINI §2.6: a preset of the mode the product hasn't got, listed greyed with that mode after its name. It can still be deleted, as any of the user's own files.
    private func drumName(_ name: String) -> some View {
        HStack(spacing: 8) {
            Text(name).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundColor(ink.opacity(0.35))
            Text(FourfoldFeatures.current.otherMode).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(1).foregroundColor(ink.opacity(0.35)).fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(name), \(FourfoldFeatures.current.otherMode.lowercased())").accessibilityAddTraits(.isButton)
        .disabled(true)
    }
}
