import Foundation

enum Updates {
    static let page = URL(string: "https://github.com/muhammadusman586/tug/releases/latest")!

    /// The newest version on GitHub, if it is newer than this one.
    static func find() async -> String? {
        guard let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
              let (data, _) = try? await URLSession(configuration: .ephemeral).data(from: URL(string: "https://api.github.com/repos/muhammadusman586/tug/releases/latest")!)
        else { return nil }
        return newer(than: current, in: data)
    }

    static func newer(than current: String, in response: Data) -> String? {
        guard let release = try? JSONSerialization.jsonObject(with: response) as? [String: Any], let tag = release["tag_name"] as? String else { return nil }
        let version = String(tag.drop { $0 == "v" })
        // It goes on his sign, so accept nothing but a version number.
        guard version.count < 12, version.allSatisfy({ $0.isASCII && $0.isNumber || $0 == "." }) else { return nil }
        return version.compare(current, options: .numeric) == .orderedDescending ? version : nil
    }
}
