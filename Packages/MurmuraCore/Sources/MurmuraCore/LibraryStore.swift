import Foundation

/// Reads and writes the mix library as a small versioned JSON file, atomically.
///
/// - A missing file gives the built-in library.
/// - A damaged file is moved aside ("Mixes (damaged 2026-11-13 21.04.05).json") and reported, never deleted.
/// - A file from a newer Murmura (higher `format`) is left alone: the library opens read-only.
public struct LibraryStore: Sendable {
    public enum LoadOutcome: Equatable, Sendable {
        case fresh
        case loaded
        case damaged(movedTo: URL?)
        case newerFormat(Int)
    }

    public let fileURL: URL

    public init(fileURL: URL) { self.fileURL = fileURL }

    public static func defaultURL(fileManager: FileManager = .default) throws -> URL {
        let support = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                          appropriateFor: nil, create: true)
        let dir = support.appendingPathComponent("Murmura", isDirectory: true)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("Mixes.json")
    }

    public func load(now: Date = Date()) -> (MixLibrary, LoadOutcome) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path) else { return (MixLibrary(), .fresh) }
        do {
            let data = try Data(contentsOf: fileURL)
            struct Header: Decodable { var format: Int? }
            let header = try JSONDecoder().decode(Header.self, from: data)
            if let format = header.format, format > MixLibrary.currentFormat {
                return (MixLibrary(), .newerFormat(format))
            }
            return (try JSONDecoder().decode(MixLibrary.self, from: data), .loaded)
        } catch {
            return (MixLibrary(), .damaged(movedTo: setAside(now: now)))
        }
    }

    public func save(_ library: MixLibrary) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        var copy = library
        copy.format = MixLibrary.currentFormat
        let data = try encoder.encode(copy)
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: fileURL, options: [.atomic])
    }

    private func setAside(now: Date) -> URL? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        let name = "Mixes (damaged \(f.string(from: now))).json"
        let dest = fileURL.deletingLastPathComponent().appendingPathComponent(name)
        do {
            try FileManager.default.moveItem(at: fileURL, to: dest)
            return dest
        } catch {
            return nil
        }
    }
}
