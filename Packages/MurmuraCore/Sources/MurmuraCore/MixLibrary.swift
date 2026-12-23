import Foundation

/// Everything the person has: their own mixes, their changes to the built-in mixes, and which mix is current.
/// A value type with no I/O; `LibraryStore` reads and writes it.
public struct MixLibrary: Codable, Equatable, Sendable {
    /// The file format this version writes. A file with a higher number is refused, never modified.
    public static let currentFormat = 1

    public var format: Int = MixLibrary.currentFormat
    public var userMixes: [Mix] = []
    /// Built-in mix ID → the person's levels for it (only when they differ from the original).
    public var builtInEdits: [String: [String: Double]] = [:]
    public var currentMixID: String = BuiltInMixes.all[0].id

    public init() {}

    // MARK: Reading

    /// Built-in mixes (with the person's changes) first, then the person's own, in the order they made them.
    public var mixes: [Mix] { BuiltInMixes.all.map(resolved) + userMixes }

    public var current: Mix { mix(id: currentMixID) ?? resolved(BuiltInMixes.all[0]) }

    public func mix(id: String) -> Mix? {
        if let builtIn = BuiltInMixes.byID[id] { return resolved(builtIn) }
        return userMixes.first { $0.id == id }
    }

    public func isEdited(_ id: String) -> Bool { builtInEdits[id] != nil }

    private func resolved(_ builtIn: Mix) -> Mix {
        guard let edit = builtInEdits[builtIn.id] else { return builtIn }
        var m = builtIn
        m.levels = edit
        return m
    }

    // MARK: Changing

    public mutating func select(_ id: String) {
        guard mix(id: id) != nil else { return }
        currentMixID = id
    }

    /// Sets a level on the current mix. Levels are remembered per mix.
    public mutating func setLevel(_ value: Double, for sound: SoundID) {
        var m = current
        m.setLevel(value, for: sound)
        replaceLevels(of: m.id, with: m.levels)
    }

    public mutating func replaceLevels(of id: String, with levels: [String: Double]) {
        let cleaned = levels.filter { $0.value > 0 }.mapValues(Mix.clamp)
        if let original = BuiltInMixes.byID[id] {
            builtInEdits[id] = cleaned == original.levels ? nil : cleaned
        } else if let i = userMixes.firstIndex(where: { $0.id == id }) {
            userMixes[i].levels = cleaned
        }
    }

    public mutating func restoreOriginal(_ id: String) {
        builtInEdits[id] = nil
    }

    /// Adds a mix and makes it current. Returns its ID.
    @discardableResult
    public mutating func add(name: String, levels: [String: Double]) -> String {
        let m = Mix(name: uniqueName(Self.cleanName(name)), levels: levels)
        userMixes.append(m)
        currentMixID = m.id
        return m.id
    }

    /// Inserts a mix back (undo of delete) at its old position.
    public mutating func insert(_ mix: Mix, at index: Int) {
        guard mix.kind == .user, !userMixes.contains(where: { $0.id == mix.id }) else { return }
        userMixes.insert(mix, at: min(max(0, index), userMixes.count))
    }

    public mutating func rename(_ id: String, to name: String) {
        guard let i = userMixes.firstIndex(where: { $0.id == id }) else { return }
        let clean = Self.cleanName(name)
        guard !clean.isEmpty else { return }
        userMixes[i].name = uniqueName(clean, ignoring: id)
    }

    /// Deletes one of the person's mixes. Built-in mixes can't be deleted. Returns the mix and its position.
    @discardableResult
    public mutating func delete(_ id: String) -> (mix: Mix, index: Int)? {
        guard let i = userMixes.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = userMixes.remove(at: i)
        if currentMixID == id {
            currentMixID = userMixes.indices.contains(i) ? userMixes[i].id
                : (userMixes.last?.id ?? BuiltInMixes.all[0].id)
        }
        return (removed, i)
    }

    public mutating func moveUserMix(from source: Int, to destination: Int) {
        guard userMixes.indices.contains(source) else { return }
        let m = userMixes.remove(at: source)
        userMixes.insert(m, at: min(max(0, destination), userMixes.count))
    }

    // MARK: Names

    public static func cleanName(_ name: String) -> String {
        let collapsed = name.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return String(collapsed.prefix(60))
    }

    /// "Evening", "Evening 2", "Evening 3"…
    public func uniqueName(_ name: String, ignoring id: String? = nil) -> String {
        let base = name.isEmpty ? "New mix" : name
        let taken = Set(mixes.filter { $0.id != id }.map { $0.name.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var n = 2
        while taken.contains("\(base) \(n)".lowercased()) { n += 1 }
        return "\(base) \(n)"
    }
}

extension MixLibrary {
    private enum CodingKeys: String, CodingKey { case format, userMixes, builtInEdits, currentMixID }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        format = try c.decodeIfPresent(Int.self, forKey: .format) ?? 1
        userMixes = try c.decodeIfPresent([Mix].self, forKey: .userMixes) ?? []
        builtInEdits = try c.decodeIfPresent([String: [String: Double]].self, forKey: .builtInEdits) ?? [:]
        currentMixID = try c.decodeIfPresent(String.self, forKey: .currentMixID) ?? BuiltInMixes.all[0].id
        // Repair what a hand edit could break: unknown current mix, duplicate IDs, out-of-range levels.
        var seen = Set<String>()
        userMixes = userMixes.filter { seen.insert($0.id).inserted && BuiltInMixes.byID[$0.id] == nil }
            .map { m in var m = m; m.kind = .user; m.levels = m.levels.filter { $0.value > 0 }.mapValues(Mix.clamp); return m }
        if mix(id: currentMixID) == nil { currentMixID = BuiltInMixes.all[0].id }
    }
}
