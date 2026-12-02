import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: DockStore

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            dockPreview
            Spacer(minLength: 0)
            footer
        }
        .padding(20)
        .sheet(isPresented: $store.showSuggestion) {
            SuggestionView().environmentObject(store)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Dock Ayraçları").font(.title2.bold())
                Text("Simgeleri sürükleyerek sırala. Aralardaki + ile boşluk, çizgi ya da uygulama ekle. Çizgiye sağ tıklayıp isim, renk, kalınlık ve uzunluk ver. Finder'dan uygulama sürükleyip bırakabilirsin. Değişiklikler \"Dock'a Uygula\" ile kaydedilir.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button {
                store.prepareEditGroups()
            } label: {
                Label("Grupları Düzenle", systemImage: "square.grid.3x1.below.line.grid.1x2")
            }
            .help("Dock'taki mevcut dizilimi ayraçlardan bölerek gruplar hâlinde düzenler")
            Button {
                store.prepareSuggestion()
            } label: {
                Label("Otomatik Grupla", systemImage: "wand.and.stars")
            }
            .help("Uygulamaları türüne göre gruplayıp aralarına isimli ayraç koymayı önerir")
        }
    }

    private var dockPreview: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            HStack(alignment: .top, spacing: 2) {
                ForEach(Array(store.items.enumerated()), id: \.element.id) { index, item in
                    InsertGap(index: index)
                    TileView(item: item)
                        .opacity(store.dragging == item.id ? 0.35 : 1)
                        .onDrag {
                            store.dragging = item.id
                            return NSItemProvider(object: item.id.uuidString as NSString)
                        }
                        .onDrop(of: [.text, .fileURL], delegate: TileDrop(target: item.id, store: store))
                }
                InsertGap(index: store.items.count)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 14)
        }
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 18))
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if let status = store.status {
                Text(status).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()

            Menu {
                StylePickerMenu(style: store.defaultStyle) { store.defaultStyle = $0 }
                Divider()
                Button("Bu stili tüm çizgilere uygula") { store.applyDefaultStyleToAll() }
            } label: {
                Label("Çizgi Stili", systemImage: "paintbrush")
            }
            .fixedSize()
            .help("Yeni eklenecek çizgilerin varsayılan görünüşü")

            Menu {
                if store.backups.isEmpty {
                    Text("Henüz yedek yok")
                }
                ForEach(store.backups.prefix(15), id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { store.restore(url) }
                }
                Divider()
                Button("Yedek klasörünü aç") {
                    try? FileManager.default.createDirectory(at: DockStore.backupDir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(DockStore.backupDir)
                }
            } label: {
                Label("Yedekler", systemImage: "clock.arrow.circlepath")
            }
            .fixedSize()

            Button("Toparla") { store.cleanUpSeparators() }
                .help("Yan yana duran ayraçları teke indirir, baştaki ve sondakileri siler")

            Button("Vazgeç") { store.reload() }
                .disabled(!store.isDirty)

            Button("Dock'a Uygula") { store.apply() }
                .keyboardShortcut(.defaultAction)
                .disabled(!store.isDirty)
        }
    }
}

// MARK: - Sürükle-bırak

@MainActor
private func dropApps(_ info: DropInfo, at index: Int, store: DockStore) -> Bool {
    let providers = info.itemProviders(for: [.fileURL])
    guard !providers.isEmpty else { return false }
    for provider in providers {
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in store.addApps([url], at: index) }
        }
    }
    return true
}

/// Bir simgenin üstüne gelindiğinde sürüklenen öğeyi onun yerine kaydırır.
private struct TileDrop: DropDelegate {
    let target: UUID
    let store: DockStore

    func dropEntered(info: DropInfo) {
        guard let dragging = store.dragging else { return }
        withAnimation(.easeInOut(duration: 0.15)) { store.move(dragging, before: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: store.dragging == nil ? .copy : .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        if store.dragging != nil {
            store.dragging = nil
            return true
        }
        let index = store.items.firstIndex { $0.id == target } ?? store.items.count
        return dropApps(info, at: index, store: store)
    }
}

/// Aralıktaki + noktasına bırakılınca öğeyi tam o konuma koyar.
private struct GapDrop: DropDelegate {
    let index: Int
    let store: DockStore

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: store.dragging == nil ? .copy : .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        if let dragging = store.dragging {
            withAnimation(.easeInOut(duration: 0.15)) { store.move(dragging, to: index) }
            store.dragging = nil
            return true
        }
        return dropApps(info, at: index, store: store)
    }
}

// MARK: - Parçalar

/// Simgeler arasındaki ekleme noktası.
private struct InsertGap: View {
    @EnvironmentObject private var store: DockStore
    let index: Int
    @StateObject private var hover = HoverState()

    var body: some View {
        Menu {
            ForEach(SeparatorStyle.allCases) { style in
                Button { store.insert(style, at: index) } label: {
                    Label(style.title, systemImage: style.symbol)
                }
            }
            Divider()
            Button { store.chooseApps(at: index) } label: {
                Label("Uygulama ekle…", systemImage: "app.badge.plus")
            }
        } label: {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(hover.on ? Color.accentColor : Color.secondary.opacity(0.35))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 18, height: 64)
        .contentShape(Rectangle())
        .onHover { hover.on = $0 }
        .onDrop(of: [.text, .fileURL], delegate: GapDrop(index: index, store: store))
        .help("Buraya ekle")
    }
}

private struct TileView: View {
    let item: DockItem

    var body: some View {
        switch item.kind {
        case .app(let label, let path):
            AppTile(item: item, label: label, path: path)
        case .other(let label):
            AppTile(item: item, label: label, path: nil)
        case .smallSpacer, .spacer, .divider:
            SeparatorTile(item: item)
        }
    }
}

private struct AppTile: View {
    @EnvironmentObject private var store: DockStore
    let item: DockItem
    let label: String
    let path: String?

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: icon)
                .resizable()
                .frame(width: 44, height: 44)
            Text(label)
                .font(.caption2)
                .lineLimit(1)
                .frame(width: 56)
        }
        .contentShape(Rectangle())
        .help(label)
        .contextMenu {
            Button(role: .destructive) { store.remove(item) } label: {
                Label("Dock'tan kaldır", systemImage: "minus.circle")
            }
        }
    }

    private var icon: NSImage {
        if let path, FileManager.default.fileExists(atPath: path) {
            return NSWorkspace.shared.icon(forFile: path)
        }
        return NSImage(systemSymbolName: "questionmark.app", accessibilityDescription: nil) ?? NSImage()
    }
}

private struct SeparatorTile: View {
    @EnvironmentObject private var store: DockStore
    let item: DockItem

    var body: some View {
        VStack(spacing: 4) {
            shape
            Text(caption)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: captionWidth)
        }
        .contentShape(Rectangle())
        .help(caption.isEmpty ? currentStyle.title : caption)
        .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        if case .divider(_, _, let style) = item.kind {
            Button("İsim ver…") { store.promptRename(item) }
            StylePickerMenu(style: style) { store.updateDivider(item, style: $0) }
            Divider()
        }
        ForEach(SeparatorStyle.allCases) { style in
            Button { store.change(item, to: style) } label: {
                Label("\(style.title) yap", systemImage: style.symbol)
            }
            .disabled(style == currentStyle)
        }
        Divider()
        Button(role: .destructive) { store.remove(item) } label: {
            Label("Kaldır", systemImage: "trash")
        }
    }

    private var currentStyle: SeparatorStyle {
        switch item.kind {
        case .spacer: return .spacer
        case .divider: return .divider
        default: return .smallSpacer
        }
    }

    private var caption: String {
        if case .divider(_, let label, _) = item.kind { return label }
        return ""
    }

    private var captionWidth: CGFloat {
        switch item.kind {
        case .divider: return 56
        case .spacer: return 44
        default: return 22
        }
    }

    @ViewBuilder
    private var shape: some View {
        switch item.kind {
        case .divider(_, _, let style):
            Capsule()
                .fill(Color(nsColor: style.tint.nsColor))
                .frame(width: max(2, 44 * style.weight.ratio * 1.2), height: 44 * style.length.ratio)
                .frame(width: 44, height: 44)
        default:
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(width: item.kind == .spacer ? 44 : 22, height: 44)
        }
    }
}

/// Renk / kalınlık / uzunluk alt menüleri.
private struct StylePickerMenu: View {
    let style: DividerStyle
    let onChange: (DividerStyle) -> Void

    var body: some View {
        Menu("Renk") {
            ForEach(DividerStyle.Tint.allCases) { tint in
                Button { var s = style; s.tint = tint; onChange(s) } label: {
                    check(tint.title, style.tint == tint)
                }
            }
        }
        Menu("Kalınlık") {
            ForEach(DividerStyle.Weight.allCases) { weight in
                Button { var s = style; s.weight = weight; onChange(s) } label: {
                    check(weight.title, style.weight == weight)
                }
            }
        }
        Menu("Uzunluk") {
            ForEach(DividerStyle.Length.allCases) { length in
                Button { var s = style; s.length = length; onChange(s) } label: {
                    check(length.title, style.length == length)
                }
            }
        }
    }

    @ViewBuilder
    private func check(_ title: String, _ selected: Bool) -> some View {
        if selected {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
        }
    }
}

// MARK: - Otomatik gruplama penceresi

private struct SuggestionView: View {
    @EnvironmentObject private var store: DockStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(store.suggestionTitle).font(.title3.bold())
            Text("Uygulamaları sürükleyerek grup içinde sırala ya da başka gruba taşı. Grup adlarını düzenleyebilir, okla grupların sırasını değiştirebilirsin. Çizgi seçersen grup adı çizginin ismi olur; boş gruplar atlanır.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(store.suggestion.indices), id: \.self) { index in
                        groupRow(index)
                    }
                    Button { store.addSuggestionGroup() } label: {
                        Label("Yeni grup", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 8)
                }
            }
            .frame(minHeight: 300)

            HStack {
                Picker("Gruplar arasına:", selection: $store.suggestionSeparator) {
                    ForEach(SeparatorStyle.allCases) { Text($0.title).tag($0) }
                }
                .fixedSize()
                Spacer()
                Button("Vazgeç") { store.showSuggestion = false }
                    .keyboardShortcut(.cancelAction)
                Button("Taslağa Uygula") { store.applySuggestion() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 520, idealWidth: 640, maxWidth: 900, minHeight: 440)
    }

    private func groupRow(_ index: Int) -> some View {
        HStack(spacing: 10) {
            VStack(spacing: 2) {
                Button { store.moveSuggestionGroup(index, by: -1) } label: { Image(systemName: "chevron.up") }
                    .disabled(index == 0)
                Button { store.moveSuggestionGroup(index, by: 1) } label: { Image(systemName: "chevron.down") }
                    .disabled(index == store.suggestion.count - 1)
            }
            .buttonStyle(.borderless)

            TextField("Grup adı", text: $store.suggestion[index].name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 140)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(store.suggestion[index].items) { item in
                        SuggestionIcon(item: item)
                    }
                    if store.suggestion[index].items.isEmpty {
                        Text("Uygulamaları buraya sürükle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.vertical, 2)
                .frame(minHeight: 34)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button { store.removeSuggestionGroup(index) } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Grubu sil (uygulamaları \"Diğer\"e geçer)")
        }
        .padding(8)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
        .contentShape(Rectangle())
        .onDrop(of: [.text], delegate: SuggestionGroupDrop(group: index, store: store))
    }
}

private struct SuggestionIcon: View {
    @EnvironmentObject private var store: DockStore
    let item: DockItem

    var body: some View {
        Group {
            if case .app(let label, let path) = item.kind {
                Image(nsImage: path.map { NSWorkspace.shared.icon(forFile: $0) } ?? NSImage())
                    .resizable()
                    .frame(width: 30, height: 30)
                    .help(label)
            } else {
                Image(systemName: "questionmark.app")
                    .resizable()
                    .frame(width: 30, height: 30)
                    .foregroundStyle(.secondary)
            }
        }
        .opacity(store.suggestionDragging == item.id ? 0.35 : 1)
        .onDrag {
            store.suggestionDragging = item.id
            return NSItemProvider(object: item.id.uuidString as NSString)
        }
        .onDrop(of: [.text], delegate: SuggestionItemDrop(target: item.id, store: store))
    }
}

/// Başka bir uygulamanın üstüne gelince onun yerine kaydırır.
private struct SuggestionItemDrop: DropDelegate {
    let target: UUID
    let store: DockStore

    func dropEntered(info: DropInfo) {
        guard let dragging = store.suggestionDragging else { return }
        withAnimation(.easeInOut(duration: 0.15)) { store.moveSuggestionItem(dragging, before: target) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        store.suggestionDragging = nil
        return true
    }
}

/// Grubun boş bir yerine bırakılınca uygulamayı o grubun sonuna ekler.
private struct SuggestionGroupDrop: DropDelegate {
    let group: Int
    let store: DockStore

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        guard let dragging = store.suggestionDragging else { return false }
        withAnimation(.easeInOut(duration: 0.15)) { store.moveSuggestionItem(dragging, toGroup: group) }
        store.suggestionDragging = nil
        return true
    }
}

private final class HoverState: ObservableObject {
    @Published var on = false
}
