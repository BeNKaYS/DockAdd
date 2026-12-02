import Foundation

/// Dock'taki uygulamaları türlerine göre gruplara ayırır.
enum GroupSuggester {
    struct Group: Identifiable {
        let id = UUID()
        var name: String
        var items: [DockItem]
        /// Grubun önündeki çizginin stili (mevcut dizilimden geliyorsa korunur).
        var dividerStyle: DividerStyle? = nil
    }

    private struct Rule {
        let group: String
        let bundlePrefixes: [String]
        let nameKeywords: [String]
    }

    private static let rules: [Rule] = [
        Rule(group: "Yapay Zeka",
             bundlePrefixes: ["com.openai.", "com.anthropic.", "com.google.gemini", "com.deepseek", "ai.perplexity",
                              "com.microsoft.copilot", "com.electron.ollama", "ai.elementlabs.lmstudio", "ai.x.grok"],
             nameKeywords: ["chatgpt", "claude", "gemini", "deepseek", "perplexity", "copilot", "ollama",
                            "lm studio", "grok", "mistral", "le chat"]),
        Rule(group: "Tarayıcılar",
             bundlePrefixes: ["com.apple.safari", "com.google.chrome", "org.mozilla.", "com.brave.", "com.microsoft.edge",
                              "com.operasoftware.", "company.thebrowser.", "com.vivaldi.", "app.zen-browser.", "com.kagi."],
             nameKeywords: ["safari", "chrome", "firefox", "brave", "edge", "opera", "vivaldi", "orion"]),
        Rule(group: "İletişim",
             bundlePrefixes: ["com.apple.mail", "com.apple.mobilesms", "com.apple.facetime", "com.apple.mobilephone",
                              "net.whatsapp.", "ru.keepcoder.telegram", "com.tdesktop.", "com.hnc.discord", "com.tinyspeck.",
                              "us.zoom.", "com.microsoft.teams", "org.whispersystems.", "com.microsoft.outlook",
                              "com.readdle.spark", "com.facebook.archon"],
             nameKeywords: ["mail", "whatsapp", "telegram", "discord", "slack", "zoom", "teams", "signal",
                            "messenger", "mesajlar", "messages", "facetime", "telefon", "phone", "outlook"]),
        Rule(group: "Geliştirme",
             bundlePrefixes: ["com.apple.terminal", "com.googlecode.iterm2", "com.apple.dt.", "com.microsoft.vscode",
                              "com.todesktop.", "com.github.", "dev.warp.", "com.docker.", "com.postmanlabs.",
                              "com.sublimetext.", "dev.zed."],
             nameKeywords: ["terminal", "iterm", "xcode", "visual studio", "cursor", "github", "git", "antigravity",
                            "warp", "docker", "postman", "sublime", "zed", "ghostty"]),
        Rule(group: "Sistem",
             bundlePrefixes: ["com.apple.systempreferences", "com.apple.appstore", "com.apple.activitymonitor",
                              "com.apple.apps.", "com.apple.launchpad"],
             nameKeywords: ["sistem ayarları", "system settings", "app store", "uygulamalar", "launchpad"]),
    ]

    private static let categoryGroups: [String: String] = [
        "public.app-category.developer-tools": "Geliştirme",
        "public.app-category.social-networking": "İletişim",
        "public.app-category.productivity": "Üretkenlik",
        "public.app-category.business": "Üretkenlik",
        "public.app-category.utilities": "Araçlar",
        "public.app-category.music": "Medya",
        "public.app-category.video": "Medya",
        "public.app-category.entertainment": "Medya",
        "public.app-category.photography": "Tasarım",
        "public.app-category.graphics-design": "Tasarım",
        "public.app-category.games": "Oyun",
        "public.app-category.education": "Eğitim",
        "public.app-category.finance": "Finans",
    ]

    static let fallbackGroup = "Diğer"

    static func suggest(for items: [DockItem]) -> [Group] {
        var groups: [Group] = []
        for item in items where !item.isSeparator {
            let name = group(for: item)
            if let index = groups.firstIndex(where: { $0.name == name }) {
                groups[index].items.append(item)
            } else {
                groups.append(Group(name: name, items: [item]))
            }
        }
        return groups
    }

    static func group(for item: DockItem) -> String {
        guard case .app(let label, let path) = item.kind else { return fallbackGroup }
        let bundle = path.flatMap { Bundle(path: $0) }
        let bundleID = bundle?.bundleIdentifier?.lowercased() ?? ""
        // Hem Türkçe hem standart küçültme: "GIT" → "git" ve "Mesajlar" gibi Türkçe adlar ikisinde de eşleşsin.
        let names = [label.lowercased(), label.lowercased(with: Locale(identifier: "tr_TR"))]

        for rule in rules {
            if rule.bundlePrefixes.contains(where: { bundleID.hasPrefix($0) }) { return rule.group }
        }
        for rule in rules {
            if rule.nameKeywords.contains(where: { keyword in names.contains { $0.contains(keyword) } }) { return rule.group }
        }
        if let category = bundle?.infoDictionary?["LSApplicationCategoryType"] as? String,
           let group = categoryGroups[category] {
            return group
        }
        return fallbackGroup
    }
}
