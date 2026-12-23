import AVFoundation
import Darwin
import MurmuraCore

/// The bundled recordings: `Sounds/manifest.json` says each loop's file, crossfade length and loudness trim.
nonisolated struct SoundManifest: Decodable, Sendable {
    struct Entry: Decodable, Sendable {
        let file: String
        /// Seconds at the end of the file that are crossfaded into its start.
        let overlap: Double
        /// Loudness trim in dB, applied when the loop is prepared.
        let gainDB: Double?
    }

    let sounds: [String: Entry]

    static let bundled: SoundManifest = {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "Sounds"),
              let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(SoundManifest.self, from: data) else {
            return SoundManifest(sounds: [:])
        }
        return manifest
    }()

    static var soundsFolder: URL? { Bundle.main.url(forResource: "Sounds", withExtension: nil) }
}

nonisolated enum LoopError: LocalizedError {
    case missing(String)
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case let .missing(name): "The recording for \(name) is missing from Murmura."
        case let .unreadable(name): "The recording for \(name) couldn't be read."
        }
    }
}

/// Prepares loops once and keeps them as read-only memory-mapped files in Caches, so a prepared loop costs
/// almost nothing in memory and starts at once next time. Decoding happens off the main thread.
actor LoopCache {
    static let shared = LoopCache()

    /// Bumped whenever LoopBuilder's output changes, so old caches are rebuilt.
    static let builderVersion = 1

    private var live: [String: WeakLoop] = [:]
    private var inFlight: [String: Task<LoopBuffer, Error>] = [:]

    private final class WeakLoop { weak var loop: LoopBuffer?; init(_ l: LoopBuffer) { loop = l } }

    func loop(_ resource: String) async throws -> LoopBuffer {
        if let existing = live[resource]?.loop { return existing }
        if let task = inFlight[resource] { return try await task.value }
        let task = Task.detached(priority: .userInitiated) { try Self.prepare(resource) }
        inFlight[resource] = task
        defer { inFlight[resource] = nil }
        let loop = try await task.value
        live[resource] = WeakLoop(loop)
        return loop
    }

    /// Whether a prepared copy exists (for the first-play loading state).
    nonisolated static func isPrepared(_ resource: String) -> Bool {
        guard let (_, cacheURL, _) = try? locations(resource) else { return false }
        return FileManager.default.fileExists(atPath: cacheURL.path)
    }

    private nonisolated static func locations(_ resource: String) throws -> (URL, URL, SoundManifest.Entry) {
        guard let entry = SoundManifest.bundled.sounds[resource], let folder = SoundManifest.soundsFolder else {
            throw LoopError.missing(resource)
        }
        let source = folder.appendingPathComponent(entry.file)
        let attrs = try FileManager.default.attributesOfItem(atPath: source.path)
        let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
        let modified = Int((attrs[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)
        let caches = try FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Loops", isDirectory: true)
        try FileManager.default.createDirectory(at: caches, withIntermediateDirectories: true)
        let key = "\(resource)-\(size)-\(modified)-\(Int(entry.overlap * 1000))-\(Int((entry.gainDB ?? 0) * 100))-v\(builderVersion)"
        return (source, caches.appendingPathComponent(key + ".pcm"), entry)
    }

    private nonisolated static func prepare(_ resource: String) throws -> LoopBuffer {
        let (source, cacheURL, entry) = try locations(resource)
        if let mapped = map(cacheURL, sampleRate: 44_100) { return mapped }
        try autoreleasepool { try streamPrepare(resource, source: source, to: cacheURL, entry: entry) }
        guard let mapped = map(cacheURL, sampleRate: 44_100) else { throw LoopError.unreadable(resource) }
        return mapped
    }

    /// Decodes the recording a chunk at a time and writes the prepared loop straight to the cache file, so
    /// preparing a loop never holds more than a few megabytes: the head (kept for the crossfade), one chunk, the tail.
    private nonisolated static func streamPrepare(_ resource: String, source: URL, to cacheURL: URL,
                                                  entry: SoundManifest.Entry) throws {
        let file: AVAudioFile
        do { file = try AVAudioFile(forReading: source, commonFormat: .pcmFormatFloat32, interleaved: false) }
        catch { throw LoopError.unreadable(resource) }
        let format = file.processingFormat
        let total = Int(file.length)
        let overlap = Int(entry.overlap * format.sampleRate)
        let loop = total - overlap
        guard format.sampleRate == 44_100, overlap > 0, loop >= overlap * 2 else { throw LoopError.unreadable(resource) }
        let gain = Float(pow(10, (entry.gainDB ?? 0) / 20))
        let chunk = 1 << 16
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(chunk, overlap))) else {
            throw LoopError.unreadable(resource)
        }
        func read(_ position: Int, _ count: Int) throws -> [[Float]] {
            file.framePosition = AVAudioFramePosition(position)
            buffer.frameLength = 0
            try file.read(into: buffer, frameCount: AVAudioFrameCount(count))
            let n = Int(buffer.frameLength)
            guard n == count, let data = buffer.floatChannelData else { throw LoopError.unreadable(resource) }
            return (0..<min(2, Int(format.channelCount))).map { Array(UnsafeBufferPointer(start: data[$0], count: n)) }
        }

        let tmp = cacheURL.deletingLastPathComponent().appendingPathComponent(UUID().uuidString + ".tmp")
        guard FileManager.default.createFile(atPath: tmp.path, contents: nil),
              let out = try? FileHandle(forWritingTo: tmp) else { throw LoopError.unreadable(resource) }
        defer { try? out.close(); try? FileManager.default.removeItem(at: tmp) }
        func write(_ samples: [Int16], atFrame frame: Int) throws {
            try out.seek(toOffset: UInt64(frame * 4))
            try samples.withUnsafeBytes { try out.write(contentsOf: Data($0)) }
        }
        do {
            let head = try read(0, overlap)
            var position = overlap
            while position < loop {
                let n = min(chunk, loop - position)
                try autoreleasepool { try write(LoopBuilder.interleave(try read(position, n), gain: gain), atFrame: position) }
                position += n
            }
            let tail = try read(loop, overlap)
            try write(LoopBuilder.crossfadedHead(head: head, tail: tail, gain: gain), atFrame: 0)
            try out.synchronize()
        } catch {
            throw LoopError.unreadable(resource)
        }
        _ = try? FileManager.default.removeItem(at: cacheURL)
        try FileManager.default.moveItem(at: tmp, to: cacheURL)
    }

    /// Maps a prepared loop read-only and touches every page once, so the audio thread never waits on the disk.
    private nonisolated static func map(_ url: URL, sampleRate: Double) -> LoopBuffer? {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, st.st_size > 4, st.st_size % 4 == 0 else { return nil }
        let length = Int(st.st_size)
        guard let raw = mmap(nil, length, PROT_READ, MAP_PRIVATE, fd, 0), raw != MAP_FAILED else { return nil }
        let bytes = raw.assumingMemoryBound(to: UInt8.self)
        var sum: UInt8 = 0
        var i = 0
        while i < length { sum &+= bytes[i]; i += 4096 }
        _ = sum
        let samples = UnsafePointer(raw.assumingMemoryBound(to: Int16.self))
        return LoopBuffer(frames: length / 4, sampleRate: sampleRate, samples: samples) { pointer in
            munmap(UnsafeMutableRawPointer(mutating: pointer), length)
        }
    }

    /// Removes prepared loops from older versions of the files or the builder.
    func pruneStale() {
        guard let caches = try? FileManager.default.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
            .appendingPathComponent("Loops") else { return }
        let keep = Set(SoundManifest.bundled.sounds.keys.compactMap { try? Self.locations($0).1.lastPathComponent })
        for name in (try? FileManager.default.contentsOfDirectory(atPath: caches.path)) ?? [] where !keep.contains(name) {
            try? FileManager.default.removeItem(at: caches.appendingPathComponent(name))
        }
    }
}
