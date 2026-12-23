import Foundation
import Testing
@testable import MurmuraCore

@Suite struct CatalogTests {
    @Test func soundsAreUniqueAndGrouped() {
        let ids = Catalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        for group in Catalog.groups {
            let sounds = Catalog.sounds(in: group)
            #expect(!sounds.isEmpty)
            #expect(sounds.map(\.indexInGroup) == Array(0..<sounds.count))
        }
    }

    @Test func noiseColoursAreGeneratedNotFiles() {
        let noise = Catalog.sounds(in: .noise)
        #expect(noise.map(\.id.rawValue) == ["white", "pink", "brown"])
        #expect(noise.allSatisfy { $0.isGenerated })
        #expect(Catalog.all.filter { !$0.isGenerated }.allSatisfy { $0.group != .noise })
    }

    @Test func builtInMixesOnlyUseKnownSounds() {
        #expect(BuiltInMixes.all.count == 6)
        for mix in BuiltInMixes.all {
            #expect(!mix.levels.isEmpty)
            for key in mix.levels.keys { #expect(Catalog.sound(SoundID(rawValue: key)) != nil, "\(mix.name): \(key)") }
            // Each built-in mix is recognisable: at least two sounds, never everything at full.
            #expect(mix.activeSounds.count >= 2)
            #expect(mix.levels.values.allSatisfy { $0 > 0 && $0 < 0.8 })
        }
        #expect(Set(BuiltInMixes.all.map(\.name)).count == 6)
    }
}

@Suite struct MixLibraryTests {
    @Test func levelsAreRememberedPerMix() {
        var lib = MixLibrary()
        let first = lib.currentMixID
        lib.setLevel(0.9, for: "wind")
        lib.select(BuiltInMixes.all[2].id)
        lib.setLevel(0.1, for: "waves")
        lib.select(first)
        #expect(lib.current.level("wind") == 0.9)
        #expect(lib.mix(id: BuiltInMixes.all[2].id)?.level("waves") == 0.1)
    }

    @Test func builtInEditsCanBeRestoredAndDisappearWhenEqual() {
        var lib = MixLibrary()
        let id = lib.currentMixID
        let original = lib.current.level("rain")
        lib.setLevel(0.2, for: "rain")
        #expect(lib.isEdited(id))
        lib.setLevel(original, for: "rain")
        #expect(!lib.isEdited(id), "setting the original level back is not an edit")
        lib.setLevel(0, for: "rain")
        lib.restoreOriginal(id)
        #expect(lib.current.level("rain") == original)
    }

    @Test func newMixesGetUniqueNamesAndBecomeCurrent() {
        var lib = MixLibrary()
        let a = lib.add(name: "Evening", levels: ["rain": 0.4])
        let b = lib.add(name: "  evening \n", levels: [:])
        #expect(lib.currentMixID == b)
        #expect(lib.mix(id: a)?.name == "Evening")
        #expect(lib.mix(id: b)?.name == "evening 2")
        #expect(lib.add(name: "Rainy study", levels: [:]) != a)
        #expect(lib.current.name == "Rainy study 2", "built-in names are taken too")
    }

    @Test func renameKeepsNamesUniqueAndIgnoresBlank() {
        var lib = MixLibrary()
        let a = lib.add(name: "One", levels: [:])
        let b = lib.add(name: "Two", levels: [:])
        lib.rename(b, to: "One")
        #expect(lib.mix(id: b)?.name == "One 2")
        lib.rename(a, to: "   ")
        #expect(lib.mix(id: a)?.name == "One")
        lib.rename(BuiltInMixes.all[0].id, to: "Mine")
        #expect(lib.mix(id: BuiltInMixes.all[0].id)?.name == BuiltInMixes.all[0].name, "built-ins can't be renamed")
    }

    @Test func deletingTheCurrentMixSelectsANeighbourAndUndoRestoresIt() throws {
        var lib = MixLibrary()
        let a = lib.add(name: "A", levels: ["fire": 0.5])
        let b = lib.add(name: "B", levels: [:])
        let c = lib.add(name: "C", levels: [:])
        lib.select(b)
        let deleted = lib.delete(b)
        let removed = try #require(deleted)
        #expect(lib.currentMixID == c)
        #expect(lib.delete(BuiltInMixes.all[0].id) == nil, "built-ins can't be deleted")
        lib.insert(removed.mix, at: removed.index)
        #expect(lib.userMixes.map(\.id) == [a, b, c])
        _ = lib.delete(c); _ = lib.delete(b)
        lib.select(a); _ = lib.delete(a)
        #expect(lib.currentMixID == BuiltInMixes.all[0].id)
    }

    @Test func levelsAreClampedAndZeroMeansOff() {
        var lib = MixLibrary()
        lib.setLevel(4, for: "fan")
        #expect(lib.current.level("fan") == 1)
        lib.setLevel(-1, for: "fan")
        #expect(lib.current.levels["fan"] == nil)
        lib.setLevel(.nan, for: "fan")
        #expect(lib.current.levels["fan"] == nil)
    }

    @Test func decodingRepairsHandEditedFiles() throws {
        let json = """
        {"userMixes":[{"id":"x","name":"Mine","kind":"builtIn","levels":{"rain":3,"fire":0,"future-sound":0.5}},
                      {"id":"x","name":"Duplicate","kind":"user","levels":{}}],
         "currentMixID":"missing"}
        """
        let lib = try JSONDecoder().decode(MixLibrary.self, from: Data(json.utf8))
        #expect(lib.userMixes.count == 1)
        #expect(lib.userMixes[0].kind == .user)
        #expect(lib.userMixes[0].levels == ["rain": 1, "future-sound": 0.5], "unknown sounds are kept for newer versions")
        #expect(lib.currentMixID == BuiltInMixes.all[0].id)
    }
}

@Suite struct LibraryStoreTests {
    func tempStore() throws -> LibraryStore {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("murmura-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return LibraryStore(fileURL: dir.appendingPathComponent("Mixes.json"))
    }

    @Test func missingFileGivesTheBuiltInLibrary() throws {
        let store = try tempStore()
        let (lib, outcome) = store.load()
        #expect(outcome == .fresh)
        #expect(lib.mixes.count == 6)
    }

    @Test func roundTrip() throws {
        let store = try tempStore()
        var lib = MixLibrary()
        lib.add(name: "Late shift", levels: ["train": 0.7, "rain": 0.2])
        lib.select(BuiltInMixes.all[3].id)
        lib.setLevel(0.33, for: "fire")
        try store.save(lib)
        let (loaded, outcome) = store.load()
        #expect(outcome == .loaded)
        #expect(loaded == lib)
    }

    @Test func damagedFileIsSetAsideNotDeleted() throws {
        let store = try tempStore()
        try Data("{ this is not json".utf8).write(to: store.fileURL)
        let (lib, outcome) = store.load(now: Date(timeIntervalSince1970: 0))
        guard case let .damaged(movedTo) = outcome, let movedTo else {
            Issue.record("expected the damaged file to be moved aside"); return
        }
        #expect(FileManager.default.fileExists(atPath: movedTo.path))
        #expect(movedTo.lastPathComponent.hasPrefix("Mixes (damaged "))
        #expect(!FileManager.default.fileExists(atPath: store.fileURL.path))
        #expect(lib == MixLibrary())
    }

    @Test func newerFormatIsRefusedAndLeftUntouched() throws {
        let store = try tempStore()
        let original = Data(#"{"format": 9, "userMixes": [], "somethingNew": true}"#.utf8)
        try original.write(to: store.fileURL)
        let (_, outcome) = store.load()
        #expect(outcome == .newerFormat(9))
        let after = try Data(contentsOf: store.fileURL)
        #expect(after == original)
    }
}
