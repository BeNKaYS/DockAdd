import AppKit

/// Çizgi ayracın görünüşü. Ayraç paketinin Info.plist'inde saklanır, böylece sonradan okunabilir.
struct DividerStyle: Codable, Equatable {
    enum Tint: String, Codable, CaseIterable, Identifiable {
        case gray, white, blue, green, yellow, orange, red, pink, purple
        var id: String { rawValue }

        var title: String {
            switch self {
            case .gray: return "Gri"
            case .white: return "Beyaz"
            case .blue: return "Mavi"
            case .green: return "Yeşil"
            case .yellow: return "Sarı"
            case .orange: return "Turuncu"
            case .red: return "Kırmızı"
            case .pink: return "Pembe"
            case .purple: return "Mor"
            }
        }

        var nsColor: NSColor {
            switch self {
            case .gray: return NSColor(srgbRed: 0.60, green: 0.60, blue: 0.62, alpha: 0.9)
            case .white: return NSColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 0.95)
            case .blue: return NSColor(srgbRed: 0.04, green: 0.52, blue: 1.00, alpha: 1)
            case .green: return NSColor(srgbRed: 0.20, green: 0.78, blue: 0.35, alpha: 1)
            case .yellow: return NSColor(srgbRed: 1.00, green: 0.80, blue: 0.00, alpha: 1)
            case .orange: return NSColor(srgbRed: 1.00, green: 0.58, blue: 0.00, alpha: 1)
            case .red: return NSColor(srgbRed: 1.00, green: 0.23, blue: 0.19, alpha: 1)
            case .pink: return NSColor(srgbRed: 1.00, green: 0.18, blue: 0.47, alpha: 1)
            case .purple: return NSColor(srgbRed: 0.69, green: 0.32, blue: 0.87, alpha: 1)
            }
        }
    }

    enum Weight: String, Codable, CaseIterable, Identifiable {
        case thin, medium, bold
        var id: String { rawValue }
        var title: String {
            switch self {
            case .thin: return "İnce"
            case .medium: return "Orta"
            case .bold: return "Kalın"
            }
        }
        /// Simge genişliğine oranı.
        var ratio: CGFloat {
            switch self {
            case .thin: return 0.03
            case .medium: return 0.05
            case .bold: return 0.08
            }
        }
    }

    enum Length: String, Codable, CaseIterable, Identifiable {
        case short, medium, long
        var id: String { rawValue }
        var title: String {
            switch self {
            case .short: return "Kısa"
            case .medium: return "Orta"
            case .long: return "Uzun"
            }
        }
        /// Simge yüksekliğine oranı.
        var ratio: CGFloat {
            switch self {
            case .short: return 0.42
            case .medium: return 0.66
            case .long: return 0.86
            }
        }
    }

    var tint: Tint = .gray
    var weight: Weight = .medium
    var length: Length = .medium

    var cacheKey: String { "\(tint.rawValue)-\(weight.rawValue)-\(length.rawValue)" }

    // MARK: - Kalıcı varsayılan stil

    private static let defaultsKey = "defaultDividerStyle"

    static var saved: DividerStyle {
        get {
            guard let data = UserDefaults.standard.data(forKey: defaultsKey),
                  let style = try? JSONDecoder().decode(DividerStyle.self, from: data) else { return DividerStyle() }
            return style
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: defaultsKey)
        }
    }
}
