import AppKit
import Foundation
import UniformTypeIdentifiers

/// Dock'taki tek bir öğe. `raw` Dock tercihlerindeki orijinal sözlüktür; dokunulmadan geri yazılır.
struct DockItem: Identifiable {
    enum Kind: Equatable {
        case app(label: String, path: String?)
        case smallSpacer
        case spacer
        case divider(path: String, label: String, style: DividerStyle)
        case other(label: String)
    }

    var id = UUID()
    var raw: [String: Any]
    var kind: Kind

    var isSeparator: Bool {
        switch kind {
        case .smallSpacer, .spacer, .divider: return true
        default: return false
        }
    }

    var isApp: Bool {
        if case .app = kind { return true } else { return false }
    }
}

enum SeparatorStyle: String, CaseIterable, Identifiable {
    case smallSpacer, spacer, divider
    var id: String { rawValue }

    var title: String {
        switch self {
        case .smallSpacer: return "Küçük boşluk"
        case .spacer: return "Geniş boşluk"
        case .divider: return "Çizgi"
        }
    }

    var symbol: String {
        switch self {
        case .smallSpacer: return "space"
        case .spacer: return "arrow.left.and.right"
        case .divider: return "line.3.horizontal.decrease"
        }
    }
}

@MainActor
final class DockStore: ObservableObject {
    @Published var items: [DockItem] = []
    @Published var isDirty = false
    @Published var status: String?
    @Published var backups: [URL] = []
    @Published var defaultStyle = DividerStyle.saved {
        didSet { DividerStyle.saved = defaultStyle }
    }

    /// Sürüklenen öğe (önizlemede yeniden sıralama için).
    @Published var dragging: UUID?

    /// Otomatik gruplama önerisi (sheet).
    @Published var showSuggestion = false
    @Published var suggestion: [GroupSuggester.Group] = []
    @Published var suggestionSeparator: SeparatorStyle = .divider
    @Published var suggestionDragging: UUID?
    @Published var suggestionTitle = "Gruplama Önerisi"

    private let domain = "com.apple.dock" as CFString
    private let key = "persistent-apps" as CFString

    nonisolated static let supportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DockAdd", isDirectory: true)
    }()
    nonisolated static let backupDir = supportDir.appendingPathComponent("Backups", isDirectory: true)

    init() {
        reload()
    }

    // MARK: - Okuma

    func reload() {
        CFPreferencesAppSynchronize(domain)
        let value = CFPreferencesCopyAppValue(key, domain) as? [[String: Any]] ?? []
        items = value.map(Self.parse)
        isDirty = false
        dragging = nil
        refreshBackups()
    }

    private static func parse(_ raw: [String: Any]) -> DockItem {
        let tileType = raw["tile-type"] as? String ?? ""
        let data = raw["tile-data"] as? [String: Any] ?? [:]
        let label = data["file-label"] as? String ?? ""
        var path: String?
        if let fileData = data["file-data"] as? [String: Any],
           let urlString = fileData["_CFURLString"] as? String,
           let url = URL(string: urlString), url.isFileURL {
            path = url.path
        }

        switch tileType {
        case "small-spacer-tile":
            return DockItem(raw: raw, kind: .smallSpacer)
        case "spacer-tile":
            return DockItem(raw: raw, kind: .spacer)
        case "file-tile":
            if let path, DividerFactory.isDivider(path: path) {
                let meta = DividerFactory.read(path: path)
                return DockItem(raw: raw, kind: .divider(path: path, label: meta.label, style: meta.style))
            }
            return DockItem(raw: raw, kind: .app(label: label, path: path))
        default:
            return DockItem(raw: raw, kind: .other(label: label.isEmpty ? tileType : label))
        }
    }

    private static func fileTile(url: URL, label: String) -> [String: Any] {
        [
            "tile-type": "file-tile",
            "tile-data": [
                "file-label": label,
                "file-type": 41,
                "file-data": [
                    "_CFURLString": url.absoluteString,
                    "_CFURLStringType": 15,
                ],
            ] as [String: Any],
        ]
    }

    // MARK: - Ayraç üretimi

    private func makeSeparator(_ style: SeparatorStyle, label: String? = nil,
                               dividerStyle: DividerStyle? = nil) throws -> DockItem {
        switch style {
        case .smallSpacer:
            return DockItem(raw: ["tile-data": [String: Any](), "tile-type": "small-spacer-tile"], kind: .smallSpacer)
        case .spacer:
            return DockItem(raw: ["tile-data": [String: Any](), "tile-type": "spacer-tile"], kind: .spacer)
        case .divider:
            let look = dividerStyle ?? defaultStyle
            let url = try DividerFactory.makeDivider(label: label ?? DividerFactory.defaultLabel, style: look)
            let meta = DividerFactory.read(path: url.path)
            return DockItem(raw: Self.fileTile(url: url, label: meta.label),
                            kind: .divider(path: url.path, label: meta.label, style: meta.style))
        }
    }

    // MARK: - Düzenleme (önce taslak, "Dock'a Uygula" ile yazılır)

    func insert(_ style: SeparatorStyle, at index: Int) {
        do {
            items.insert(try makeSeparator(style), at: min(index, items.count))
            isDirty = true
        } catch {
            status = "Ayraç oluşturulamadı: \(error.localizedDescription)"
        }
    }

    func remove(_ item: DockItem) {
        items.removeAll { $0.id == item.id }
        isDirty = true
    }

    func change(_ item: DockItem, to style: SeparatorStyle) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        var label: String?
        var look: DividerStyle?
        if case .divider(_, let l, let s) = item.kind { label = l; look = s }
        do {
            items[index] = try makeSeparator(style, label: label, dividerStyle: look)
            isDirty = true
        } catch {
            status = "Ayraç değiştirilemedi: \(error.localizedDescription)"
        }
    }

    /// Çizginin ismini veya stilini değiştirir. Dock simge önbelleğine takılmamak için yeni paket üretilir.
    func updateDivider(_ item: DockItem, label: String? = nil, style: DividerStyle? = nil) {
        guard let index = items.firstIndex(where: { $0.id == item.id }),
              case .divider(_, let oldLabel, let oldStyle) = item.kind else { return }
        do {
            items[index] = try makeSeparator(.divider, label: label ?? oldLabel, dividerStyle: style ?? oldStyle)
            isDirty = true
        } catch {
            status = "Çizgi güncellenemedi: \(error.localizedDescription)"
        }
    }

    func promptRename(_ item: DockItem) {
        guard case .divider(_, let label, _) = item.kind else { return }
        let alert = NSAlert()
        alert.messageText = "Ayraç ismi"
        alert.informativeText = "Dock'ta çizginin üstüne gelince bu isim görünür (ör. \"Yapay Zeka\", \"İletişim\")."
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = label
        alert.accessoryView = field
        alert.addButton(withTitle: "Kaydet")
        alert.addButton(withTitle: "Vazgeç")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let newLabel = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if newLabel != label { updateDivider(item, label: newLabel) }
    }

    /// Varsayılan stili Dock'taki bütün çizgilere uygular.
    func applyDefaultStyleToAll() {
        for item in items {
            if case .divider(_, _, let style) = item.kind, style != defaultStyle {
                updateDivider(item, style: defaultStyle)
            }
        }
    }

    func move(_ id: UUID, before target: UUID) {
        guard id != target,
              let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == target }) else { return }
        let item = items.remove(at: from)
        items.insert(item, at: to)
        isDirty = true
    }

    /// Öğeyi verilen konuma taşır (konum, taşımadan önceki dizine göredir).
    func move(_ id: UUID, to index: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }) else { return }
        let target = from < index ? index - 1 : index
        guard target != from else { return }
        let item = items.remove(at: from)
        items.insert(item, at: min(max(target, 0), items.count))
        isDirty = true
    }

    func moveToEnd(_ id: UUID) {
        guard let from = items.firstIndex(where: { $0.id == id }), from != items.count - 1 else { return }
        items.append(items.remove(at: from))
        isDirty = true
    }

    func addApps(_ urls: [URL], at index: Int) {
        var position = min(index, items.count)
        for url in urls where url.pathExtension == "app" {
            let existing = items.contains {
                if case .app(_, let path) = $0.kind { return path == url.path } else { return false }
            }
            if existing { continue }
            let label = FileManager.default.displayName(atPath: url.path)
                .replacingOccurrences(of: ".app", with: "")
            items.insert(DockItem(raw: Self.fileTile(url: url, label: label),
                                  kind: .app(label: label, path: url.path)), at: position)
            position += 1
            isDirty = true
        }
    }

    func chooseApps(at index: Int) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Dock'a Ekle"
        guard panel.runModal() == .OK else { return }
        addApps(panel.urls, at: index)
    }

    /// Ardışık ayraçları teke indirir, baştaki ve sondaki ayraçları kaldırır.
    func cleanUpSeparators() {
        var result: [DockItem] = []
        for item in items {
            if item.isSeparator, result.last?.isSeparator ?? true { continue }
            result.append(item)
        }
        while result.last?.isSeparator == true { result.removeLast() }
        if result.count != items.count {
            items = result
            isDirty = true
        }
    }

    // MARK: - Otomatik gruplama

    func prepareSuggestion() {
        suggestion = GroupSuggester.suggest(for: items)
        suggestionTitle = "Gruplama Önerisi"
        showSuggestion = true
    }

    /// Mevcut dizilimi ayraçlardan bölerek gruplara ayırır ve düzenleme penceresini açar.
    func prepareEditGroups() {
        var groups: [GroupSuggester.Group] = []
        var current = GroupSuggester.Group(name: "Grup 1", items: [])
        var separatorCounts: [SeparatorStyle: Int] = [:]

        for item in items {
            switch item.kind {
            case .smallSpacer, .spacer, .divider:
                var name = "Grup \(groups.count + 2)"
                var style: DividerStyle?
                switch item.kind {
                case .divider(_, let label, let s):
                    name = label
                    style = s
                    separatorCounts[.divider, default: 0] += 1
                case .spacer:
                    separatorCounts[.spacer, default: 0] += 1
                default:
                    separatorCounts[.smallSpacer, default: 0] += 1
                }
                if !current.items.isEmpty { groups.append(current) }
                current = GroupSuggester.Group(name: name, items: [], dividerStyle: style)
            default:
                current.items.append(item)
            }
        }
        if !current.items.isEmpty { groups.append(current) }

        // İlk grubun önünde ayraç olmadığı için adı kullanılmaz; okunaklı bir ad ver.
        if let first = groups.first, first.name.hasPrefix("Grup ") || first.dividerStyle == nil {
            groups[0].name = "Baş"
        }

        suggestion = groups
        // Dock'ta en çok hangi ayraç kullanılıyorsa onu seç; çizgi varsa çizgi.
        if separatorCounts[.divider] != nil {
            suggestionSeparator = .divider
        } else if let most = separatorCounts.max(by: { $0.value < $1.value })?.key {
            suggestionSeparator = most
        }
        suggestionTitle = "Grupları Düzenle"
        showSuggestion = true
    }

    func moveSuggestionGroup(_ index: Int, by offset: Int) {
        let target = index + offset
        guard suggestion.indices.contains(index), suggestion.indices.contains(target) else { return }
        suggestion.swapAt(index, target)
    }

    private func locateSuggestion(_ id: UUID) -> (group: Int, item: Int)? {
        for (g, group) in suggestion.enumerated() {
            if let i = group.items.firstIndex(where: { $0.id == id }) { return (g, i) }
        }
        return nil
    }

    /// Öneri içindeki bir uygulamayı başka bir uygulamanın önüne taşır (gruplar arası da olabilir).
    func moveSuggestionItem(_ id: UUID, before target: UUID) {
        guard id != target, let from = locateSuggestion(id) else { return }
        let item = suggestion[from.group].items.remove(at: from.item)
        guard let to = locateSuggestion(target) else {
            suggestion[from.group].items.insert(item, at: from.item)
            return
        }
        // Aynı grupta sağa doğru taşırken hedefin arkasına geç, yoksa öğe yerinde sayılır.
        let index = (from.group == to.group && from.item <= to.item) ? to.item + 1 : to.item
        suggestion[to.group].items.insert(item, at: min(index, suggestion[to.group].items.count))
    }

    /// Öneri içindeki bir uygulamayı bir grubun sonuna taşır.
    func moveSuggestionItem(_ id: UUID, toGroup group: Int) {
        guard suggestion.indices.contains(group), let from = locateSuggestion(id) else { return }
        if from.group == group, from.item == suggestion[group].items.count - 1 { return }
        let item = suggestion[from.group].items.remove(at: from.item)
        suggestion[group].items.append(item)
    }

    func addSuggestionGroup() {
        suggestion.append(GroupSuggester.Group(name: "Yeni Grup", items: []))
    }

    /// Grubu siler; içindeki uygulamalar "Diğer" grubuna geçer.
    func removeSuggestionGroup(_ index: Int) {
        guard suggestion.indices.contains(index) else { return }
        let removed = suggestion.remove(at: index)
        guard !removed.items.isEmpty else { return }
        if let other = suggestion.firstIndex(where: { $0.name == GroupSuggester.fallbackGroup }) {
            suggestion[other].items.append(contentsOf: removed.items)
        } else {
            suggestion.append(GroupSuggester.Group(name: GroupSuggester.fallbackGroup, items: removed.items))
        }
    }

    func applySuggestion() {
        do {
            var result: [DockItem] = []
            for (index, group) in suggestion.filter({ !$0.items.isEmpty }).enumerated() {
                if index > 0 {
                    result.append(try makeSeparator(suggestionSeparator, label: group.name,
                                                    dividerStyle: group.dividerStyle))
                }
                result.append(contentsOf: group.items)
            }
            items = result
            isDirty = true
            showSuggestion = false
            status = "Gruplama taslağa eklendi; beğendiysen \"Dock'a Uygula\"ya bas."
        } catch {
            status = "Gruplama uygulanamadı: \(error.localizedDescription)"
        }
    }

    // MARK: - Uygulama

    func apply() {
        do {
            try backup()
            let array = items.map(\.raw) as CFArray
            CFPreferencesSetAppValue(key, array, domain)
            guard CFPreferencesAppSynchronize(domain) else {
                status = "Dock ayarları yazılamadı."
                return
            }
            DividerFactory.removeUnused(keeping: Set(items.compactMap {
                if case .divider(let path, _, _) = $0.kind { return path } else { return nil }
            }))
            restartDock()
            status = "Dock güncellendi."
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.reload()
            }
        } catch {
            status = "Hata: \(error.localizedDescription)"
        }
    }

    // MARK: - Yedekler

    @discardableResult
    func backup() throws -> URL {
        try FileManager.default.createDirectory(at: Self.backupDir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        let url = Self.backupDir.appendingPathComponent("dock-\(formatter.string(from: Date())).plist")
        try run("/usr/bin/defaults", ["export", "com.apple.dock", url.path])
        refreshBackups()
        return url
    }

    func restore(_ url: URL) {
        do {
            try run("/usr/bin/defaults", ["import", "com.apple.dock", url.path])
            restartDock()
            status = "Yedek geri yüklendi: \(url.lastPathComponent)"
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.reload()
            }
        } catch {
            status = "Geri yükleme başarısız: \(error.localizedDescription)"
        }
    }

    func refreshBackups() {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: Self.backupDir, includingPropertiesForKeys: nil)) ?? []
        backups = files.filter { $0.pathExtension == "plist" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func restartDock() {
        try? run("/usr/bin/killall", ["Dock"])
    }

    private func run(_ tool: String, _ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw NSError(domain: "DockAdd", code: Int(process.terminationStatus),
                          userInfo: [NSLocalizedDescriptionKey: "\(tool) \(process.terminationStatus) koduyla çıktı"])
        }
    }
}
