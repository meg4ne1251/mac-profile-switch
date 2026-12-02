import AppKit

struct ChromeProfile: Equatable {
    let directory: String
    let name: String
    var color: UInt32? = nil
}

enum ChromeError: LocalizedError {
    case notInstalled
    case profileAccessDenied
    case profileListUnavailable
    case noProfiles
    case profileRemoved
    case launchFailed
    case deliveryUnconfirmed

    var errorDescription: String? {
        switch self {
        case .notInstalled: "Google Chrome が見つかりません。"
        case .profileAccessDenied: "macOS が Chrome のプロファイル情報へのアクセスを拒否しました。"
        case .profileListUnavailable: "Chrome のプロファイル一覧を読み込めませんでした。"
        case .noProfiles: "使用できる Chrome プロファイルがありません。"
        case .profileRemoved: "選んだ Chrome プロファイルは利用できなくなりました。"
        case .launchFailed: "Google Chrome にリンクを渡せませんでした。"
        case .deliveryUnconfirmed: "Google Chrome がリンクを受け取ったか確認できませんでした。"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .notInstalled: "Google Chrome Stable をインストールしてください。"
        case .profileAccessDenied:
            "「システム設定」→「プライバシーとセキュリティ」→「ファイルとフォルダ」で、Mac Profile Switch の Google Chrome へのアクセスを確認してください。"
        case .profileListUnavailable, .noProfiles:
            "Chrome でプロファイルを作成または確認してから、リンクを開き直してください。"
        case .profileRemoved, .launchFailed: "リンクを開き直してください。"
        case .deliveryUnconfirmed: "Chrome でリンクが開いているか確認してください。"
        }
    }
}

struct Chrome {
    static let bundleIdentifier = "com.google.Chrome"
    static let standardDataDirectory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Google/Chrome", isDirectory: true)

    let executable: URL
    var dataDirectory = Chrome.standardDataDirectory

    func profiles() throws -> [ChromeProfile] {
        let localState = dataDirectory.appendingPathComponent("Local State")
        let data: Data
        do {
            data = try Data(contentsOf: localState)
        } catch let error as NSError {
            if error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoPermissionError {
                throw ChromeError.profileAccessDenied
            }
            throw ChromeError.profileListUnavailable
        }

        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let profile = root["profile"] as? [String: Any],
              let cache = profile["info_cache"] as? [String: Any] else {
            throw ChromeError.profileListUnavailable
        }

        let profiles = cache.compactMap { directory, value -> ChromeProfile? in
            guard directory != ".", directory != "..", !directory.isEmpty,
                  !directory.contains("/"), !directory.contains("\0"),
                  !["Guest Profile", "System Profile"].contains(directory),
                  let entry = value as? [String: Any],
                  entry["is_omitted"] as? Bool != true else {
                return nil
            }

            let path = dataDirectory.appendingPathComponent(directory, isDirectory: true)
            guard let file = try? path.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
                  file.isDirectory == true, file.isSymbolicLink == false else {
                return nil
            }

            let name = (entry["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            return ChromeProfile(
                directory: directory,
                name: name.flatMap { $0.isEmpty ? nil : $0 } ?? directory,
                color: Self.profileColor(in: entry)
            )
        }.sorted {
            let order = $0.name.localizedStandardCompare($1.name)
            if order == .orderedSame {
                return $0.directory.localizedStandardCompare($1.directory) == .orderedAscending
            }
            return order == .orderedAscending
        }

        return profiles
    }

    private static func profileColor(in entry: [String: Any]) -> UInt32? {
        // Chromium stores theme colors as signed 32-bit ARGB values.
        for key in ["profile_highlight_color", "profile_color_seed", "default_avatar_fill_color"] {
            if let signed = entry[key] as? Int32 {
                let argb = UInt32(bitPattern: signed)
                if argb >> 24 != 0 { return argb & 0x00ff_ffff }
            }
        }
        return nil
    }

    static func isWebLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            return false
        }
        return url.host?.isEmpty == false
    }

    func open(_ url: URL, in profile: ChromeProfile) throws -> NSRunningApplication? {
        guard try profiles().contains(where: { $0.directory == profile.directory }) else {
            throw ChromeError.profileRemoved
        }

        let arguments = [
            "--user-data-dir=\(dataDirectory.path)",
            "--profile-directory=\(profile.directory)",
            "--", url.absoluteString
        ]
        if let running = try ChromeSingleton(executable: executable, dataDirectory: dataDirectory).open(arguments) {
            return running
        }

        // Launch with the same profile arguments if Chrome has no usable running instance.
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw ChromeError.launchFailed
        }
        return nil
    }
}
