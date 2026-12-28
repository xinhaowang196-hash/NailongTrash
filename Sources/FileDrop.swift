import AppKit

enum FileDrop {
    // Never register the app as a document handler or accept file promises, text, or remote URLs.
    // Treat the drag as one batch. If validation fails, leave the whole batch alone.
    static func localItems(_ urls: [URL]) -> [URL]? {
        guard !urls.isEmpty else { return nil }
        let manager = FileManager.default
        let home = manager.homeDirectoryForCurrentUser.standardizedFileURL.path
        let app = Bundle.main.bundleURL.standardizedFileURL.path
        let protected = [
            "/", "/Users", "/Applications", "/Library", "/Volumes", "/private", "/usr", "/System",
            home, home + "/Library", home + "/Desktop", home + "/Downloads", home + "/Documents",
        ]
        var seen = Set<String>()
        var result: [URL] = []
        for raw in urls {
            guard raw.isFileURL, (raw.host ?? "").isEmpty || raw.host == "localhost" else { return nil }
            let item = raw.standardizedFileURL
            let path = item.path
            guard !protected.contains(path), !path.hasPrefix("/System/"),
                path != app, !app.hasPrefix(path + "/"), !path.hasPrefix(app + "/"),
                !item.pathComponents.contains(where: { [".Trash", ".Trashes"].contains($0) }),
                let metadata = try? item.resourceValues(forKeys: [.volumeIsLocalKey, .isVolumeKey]),
                metadata.volumeIsLocal == true, metadata.isVolume != true
            else { return nil }
            if seen.insert(path).inserted { result.append(item) }
        }
        // Avoid attempting a second move on a descendant of a selected folder.
        return result.filter { url in
            var parent = url.deletingLastPathComponent()
            while parent.path.count > 1 {
                if seen.contains(parent.path) { return false }
                parent.deleteLastPathComponent()
            }
            return true
        }
    }

    static func read(_ pasteboard: NSPasteboard) -> [URL]? {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else { return nil }
        let list = items.compactMap { item -> URL? in
            guard let path = item.string(forType: .fileURL) else { return nil }
            return URL(string: path)
        }
        return list.count == items.count ? localItems(list) : nil
    }

    static func recycle(_ items: [URL], done: @escaping (Int, String?) -> Void) {
        // The OS chooses the correct trash and reports partial success. No deletion fallback.
        DispatchQueue.main.async {
            NSWorkspace.shared.recycle(items) { moved, error in
                DispatchQueue.main.async {
                    done(moved.count, error?.localizedDescription)
                }
            }
        }
    }
}
