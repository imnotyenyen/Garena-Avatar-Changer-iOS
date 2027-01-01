import SwiftUI

/// Four original, hand-drawn gradient icons (no real people's photos — see chat).
func logoFile(_ i: Int) -> String { "logo\(i).png" }
func logoNames() -> [String] {
    [t("Trời xanh", "Sky"), t("Hoàng hôn", "Sunset"), t("Đêm sao", "Starry night"), t("Bạc hà", "Mint")]
}

/// Saved Garena account *names* only — never the password. Stored as newline-joined
/// text in UserDefaults since @AppStorage has no built-in [String] support.
enum SavedAccounts {
    private static let key = "savedAccountsRaw"

    static func list() -> [String] {
        (UserDefaults.standard.string(forKey: key) ?? "")
            .split(separator: "\n").map(String.init)
    }

    static func add(_ name: String) {
        guard !name.isEmpty else { return }
        var l = list().filter { $0 != name }
        l.insert(name, at: 0)
        if l.count > 5 { l = Array(l.prefix(5)) }
        UserDefaults.standard.set(l.joined(separator: "\n"), forKey: key)
    }

    static func remove(_ name: String) {
        UserDefaults.standard.set(list().filter { $0 != name }.joined(separator: "\n"), forKey: key)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

/// Up to 6 most recent successfully-changed avatars, kept on-device only, so the
/// person can reuse one without picking it again. Can be hidden (blurred) or cleared
/// entirely from Settings.
enum HistoryStore {
    private static let key = "historyFiles"
    private static var dir: URL {
        let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AvatarHistory", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func files() -> [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    static func save(_ data: Data) {
        let name = UUID().uuidString + ".png"
        try? data.write(to: dir.appendingPathComponent(name))
        var list = files()
        list.insert(name, at: 0)
        while list.count > 6 {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(list.removeLast()))
        }
        UserDefaults.standard.set(list, forKey: key)
    }

    static func image(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: dir.appendingPathComponent(name).path)
    }

    static func clear() {
        for name in files() { try? FileManager.default.removeItem(at: dir.appendingPathComponent(name)) }
        UserDefaults.standard.removeObject(forKey: key)
    }
}
