import AppKit
import Foundation

/// macOS Dock'ta yerleşik "çizgi" yok. Her çizgi, simgesi ince dikey bir çizgi olan,
/// açılınca hemen kapanan minik bir uygulama paketidir. Dock aynı paketi iki kez
/// göstermediği için her ayraç ayrı bir paket olarak üretilir.
///
/// Yerleşim: Dividers/<kimlik>/<isim>.app — paketin dosya adı Dock'ta üstüne gelince görünen isimdir.
enum DividerFactory {
    static let defaultLabel = "Ayraç"
    static let dir = DockStore.supportDir.appendingPathComponent("Dividers", isDirectory: true)
    private static let iconDir = DockStore.supportDir.appendingPathComponent("Icons", isDirectory: true)
    private static let infoKey = "DockAdd"

    static func isDivider(path: String) -> Bool {
        path.hasPrefix(dir.path)
    }

    static func makeDivider(label: String, style: DividerStyle) throws -> URL {
        let fm = FileManager.default
        let id = UUID().uuidString.prefix(8).lowercased()
        let name = sanitized(label)
        let app = dir.appendingPathComponent(String(id), isDirectory: true)
            .appendingPathComponent("\(name).app", isDirectory: true)
        let contents = app.appendingPathComponent("Contents")
        let macOS = contents.appendingPathComponent("MacOS")
        try fm.createDirectory(at: macOS, withIntermediateDirectories: true)

        let info: [String: Any] = [
            "CFBundleIdentifier": "app.dockadd.divider.\(id)",
            "CFBundleName": name,
            "CFBundleDisplayName": name,
            "CFBundleExecutable": "divider",
            "CFBundlePackageType": "APPL",
            "CFBundleVersion": "1",
            "LSUIElement": true,
            infoKey: [
                "label": name,
                "tint": style.tint.rawValue,
                "weight": style.weight.rawValue,
                "length": style.length.rawValue,
            ],
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))

        let exe = macOS.appendingPathComponent("divider")
        try "#!/bin/sh\nexit 0\n".write(to: exe, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: exe.path)

        try applyIcon(style, to: app)
        return app
    }

    /// Paketten isim ve stili okur (eski sürümün ürettiği ayraçlar için varsayılanlar döner).
    static func read(path: String) -> (label: String, style: DividerStyle) {
        let infoURL = URL(fileURLWithPath: path).appendingPathComponent("Contents/Info.plist")
        guard let info = NSDictionary(contentsOf: infoURL) as? [String: Any],
              let meta = info[infoKey] as? [String: String] else {
            return (defaultLabel, DividerStyle())
        }
        var style = DividerStyle()
        if let raw = meta["tint"], let v = DividerStyle.Tint(rawValue: raw) { style.tint = v }
        if let raw = meta["weight"], let v = DividerStyle.Weight(rawValue: raw) { style.weight = v }
        if let raw = meta["length"], let v = DividerStyle.Length(rawValue: raw) { style.length = v }
        return (meta["label"] ?? defaultLabel, style)
    }

    /// Dock'ta artık bulunmayan ayraç paketlerini siler.
    static func removeUnused(keeping used: Set<String>) {
        let fm = FileManager.default
        let usedPaths = used.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        guard let entries = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for entry in entries {
            let path = entry.standardizedFileURL.path
            let inUse = usedPaths.contains { $0 == path || $0.hasPrefix(path + "/") }
            if !inUse { try? fm.removeItem(at: entry) }
        }
    }

    private static func sanitized(_ label: String) -> String {
        let cleaned = label
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? defaultLabel : String(cleaned.prefix(60))
    }

    // MARK: - Simge

    /// macOS 26+ paketin içindeki (CFBundleIconFile) şeffaf simgeleri gri bir kutuya koyuyor.
    /// Finder'ın "özel simge" yöntemiyle verilen simge ise olduğu gibi gösteriliyor.
    static func applyIcon(_ style: DividerStyle, to app: URL) throws {
        guard let image = NSImage(contentsOf: try iconFile(style)),
              NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) else {
            throw NSError(domain: "DockAdd", code: 4,
                          userInfo: [NSLocalizedDescriptionKey: "Ayraç simgesi atanamadı"])
        }
    }

    private static func iconFile(_ style: DividerStyle) throws -> URL {
        let fm = FileManager.default
        let target = iconDir.appendingPathComponent("\(style.cacheKey).icns")
        if fm.fileExists(atPath: target.path) { return target }

        let iconset = fm.temporaryDirectory.appendingPathComponent("divider-\(UUID().uuidString).iconset")
        try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: iconset) }

        for base in [16, 32, 128, 256, 512] {
            try png(style, size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
            try png(style, size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
        }

        try fm.createDirectory(at: iconDir, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        process.arguments = ["-c", "icns", iconset.path, "-o", target.path]
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw NSError(domain: "DockAdd", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "iconutil simgeyi oluşturamadı"])
        }
        return target
    }

    /// Şeffaf zemin üzerinde ortalanmış, yuvarlak uçlu dikey çizgi.
    private static func png(_ style: DividerStyle, size: Int) throws -> Data {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { throw NSError(domain: "DockAdd", code: 2) }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = CGFloat(size)
        let width = max(1, s * style.weight.ratio)
        let height = s * style.length.ratio
        let rect = NSRect(x: (s - width) / 2, y: (s - height) / 2, width: width, height: height)
        style.tint.nsColor.setFill()
        NSBezierPath(roundedRect: rect, xRadius: width / 2, yRadius: width / 2).fill()
        NSGraphicsContext.restoreGraphicsState()

        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "DockAdd", code: 3)
        }
        return data
    }
}
