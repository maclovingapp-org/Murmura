import MurmuraCore

/// Sample mixes for the Debug fixture mode (`-MurmuraFixtures`), tests and screenshots.
/// They live in a temporary library and never touch the person's own mixes.
enum Fixtures {
    static func populate(_ library: inout MixLibrary) {
        library.add(name: "Late shift", levels: ["train": 0.58, "rain": 0.36, "rainroof": 0.22, "brown": 0.18, "wind": 0.14])
        library.add(name: "Reading by the sea", levels: ["waves": 0.5, "wind": 0.18, "fire": 0.26])
        library.add(name: "Monday inbox", levels: ["cafe": 0.48, "pink": 0.12])
        library.select(BuiltInMixes.all[0].id)
    }
}
