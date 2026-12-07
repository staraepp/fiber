import CryptoKit
import Foundation

/// Lyrics saved on the device, so a song you've opened once keeps its synced
/// lyrics and word timing with no connection. Application Support, not Caches,
/// because the system may empty Caches and the lyrics are hard to fetch twice.
nonisolated enum LyricsStore {
    private static let directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("Lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    private static func url(for id: MediaID) -> URL {
        let digest = SHA256.hash(data: Data(id.key.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(digest).appendingPathExtension("json")
    }

    static func load(_ id: MediaID) -> Lyrics? {
        guard let data = try? Data(contentsOf: url(for: id)) else { return nil }
        return try? JSONDecoder().decode(Lyrics.self, from: data)
    }

    static func contains(_ id: MediaID) -> Bool {
        FileManager.default.fileExists(atPath: url(for: id).path)
    }

    static func save(_ lyrics: Lyrics, for id: MediaID) {
        guard let data = try? JSONEncoder().encode(lyrics) else { return }
        try? data.write(to: url(for: id), options: .atomic)
    }
}
