// Cuts the bundled loops from the CC0 / public-domain source recordings listed in LICENSES.md.
//
//   swift script/make-loops.swift <folder with the source files>
//
// For each entry in script/loops.json: takes `length + overlap` seconds from `start`, converts to 44.1 kHz
// stereo, sets the loudness to `targetRMS`, and writes AAC (160 kbps) to App/Resources/Sounds/<id>.m4a, plus
// Sounds/manifest.json. The app crossfades the last `overlap` seconds into the start when it prepares a loop.
import AVFoundation
import Foundation

struct Spec: Decodable { let id, source: String; let start, length, overlap, targetRMS: Double }
struct Specs: Decodable { let loops: [Spec] }

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let sources = URL(fileURLWithPath: CommandLine.arguments[1])
let specs = try JSONDecoder().decode(Specs.self, from: Data(contentsOf: root.appendingPathComponent("script/loops.json")))
let out = root.appendingPathComponent("App/Resources/Sounds")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let only = Set(CommandLine.arguments.dropFirst(2))

var manifest: [String: [String: Double]] = [:]
for spec in specs.loops {
    let dest = out.appendingPathComponent("\(spec.id).m4a")
    manifest[spec.id] = ["overlap": spec.overlap, "gainDB": 0]
    if !only.isEmpty && !only.contains(spec.id) { continue }
    let file = try AVAudioFile(forReading: sources.appendingPathComponent(spec.source), commonFormat: .pcmFormatFloat32, interleaved: false)
    let inFormat = file.processingFormat
    // Read two seconds more than needed, then slide the cut (up to 2 s later) so the loop point doesn't land on a
    // transient: the loop point is where the recording continues into its own crossfaded start.
    let sr = inFormat.sampleRate
    let startFrame = AVAudioFramePosition(spec.start * sr)
    let needed = AVAudioFrameCount((spec.length + spec.overlap) * sr)
    let slack = AVAudioFrameCount(2 * sr)
    guard startFrame + AVAudioFramePosition(needed + slack) <= file.length else { fatalError("\(spec.id): range is past the end") }
    file.framePosition = startFrame
    let wide = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: needed + slack)!
    try file.read(into: wide, frameCount: needed + slack)
    func windowDB(_ from: Int, _ count: Int) -> Double {
        var acc = 0.0
        for c in 0..<Int(inFormat.channelCount) { let d = wide.floatChannelData![c]; for i in from..<from + count { acc += Double(d[i] * d[i]) } }
        return 10 * log10(acc / Double(count * Int(inFormat.channelCount)) + 1e-12)
    }
    let w = Int(0.05 * sr)
    let loopFrames = Int(spec.length * sr)
    var bestShift = 0, bestScore = Double.infinity
    for shift in stride(from: 0, to: Int(slack) - w, by: Int(0.025 * sr)) {
        let l = shift + loopFrames
        let score = abs(windowDB(l - w, w) - windowDB(l, w)) + abs(windowDB(l - 4 * w, 4 * w) - windowDB(l, 4 * w))
        if score < bestScore { bestScore = score; bestShift = shift }
    }
    let inFrames = needed
    let inBuffer = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: inFrames)!
    inBuffer.frameLength = inFrames
    for c in 0..<Int(inFormat.channelCount) {
        inBuffer.floatChannelData![c].update(from: wide.floatChannelData![c] + bestShift, count: Int(inFrames))
    }

    // Resample to 44.1 kHz, keeping the channel count.
    let midFormat = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: inFormat.channelCount)!
    let converter = AVAudioConverter(from: inFormat, to: midFormat)!
    converter.sampleRateConverterQuality = AVAudioQuality.max.rawValue
    let outFrames = AVAudioFrameCount((spec.length + spec.overlap) * 44_100)
    let mid = AVAudioPCMBuffer(pcmFormat: midFormat, frameCapacity: outFrames + 4096)!
    var fed = false
    var error: NSError?
    converter.convert(to: mid, error: &error) { _, status in
        if fed { status.pointee = .endOfStream; return nil }
        fed = true; status.pointee = .haveData; return inBuffer
    }
    if let error { throw error }
    let frames = Int(min(mid.frameLength, outFrames))

    // Stereo (mono is copied to both sides), loudness to target.
    let stereo = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
    let buffer = AVAudioPCMBuffer(pcmFormat: stereo, frameCapacity: AVAudioFrameCount(frames))!
    buffer.frameLength = AVAudioFrameCount(frames)
    let src = mid.floatChannelData!
    var sum = 0.0
    for c in 0..<2 {
        let s = src[min(c, Int(midFormat.channelCount) - 1)]
        for i in 0..<frames { let v = s[i]; buffer.floatChannelData![c][i] = v; sum += Double(v * v) }
    }
    let rms = 10 * log10(sum / Double(frames * 2))
    // Gain to the target loudness, but never push the loud moments more than 6 dB into the soft limiter below.
    // The 99.99th percentile, so one stray pop doesn't decide the loudness of a whole fire.
    var mags: [Float] = []
    for c in 0..<2 { for i in stride(from: 0, to: frames, by: 2) { mags.append(abs(buffer.floatChannelData![c][i])) } }
    mags.sort()
    let peakIn = mags[min(mags.count - 1, Int(Double(mags.count) * 0.9999))]
    var gain = Float(pow(10, (spec.targetRMS - rms) / 20))
    gain = min(gain, 1.8 / max(peakIn, 1e-6))
    // Soft limiter: transparent below 0.6, then a smooth knee that never exceeds 0.95 (crackles and gusts keep
    // their shape, they are just held down).
    func limit(_ x: Float) -> Float {
        let a = abs(x)
        if a <= 0.6 { return x }
        let y = 0.6 + 0.35 * tanh((a - 0.6) / 0.35)
        return x < 0 ? -y : y
    }
    var sumOut = 0.0
    var limited = 0
    for c in 0..<2 {
        for i in 0..<frames {
            let v = buffer.floatChannelData![c][i] * gain
            if abs(v) > 0.6 { limited += 1 }
            let y = limit(v)
            buffer.floatChannelData![c][i] = y
            sumOut += Double(y * y)
        }
    }
    let rmsOut = 10 * log10(sumOut / Double(frames * 2))
    try? FileManager.default.removeItem(at: dest)
    let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100,
                                   AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 160_000]
    do {
        let writer = try AVAudioFile(forWriting: dest, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        try writer.write(from: buffer)
    }
    let check = try AVAudioFile(forReading: dest)
    print(String(format: "%@: from %.2f s, %.1f s, %.1f dB in, %+.1f dB gain, %.1f dB out, %.3f%% of samples limited, %d of %d frames read back",
                 spec.id, spec.start + Double(bestShift) / sr, Double(frames) / 44_100, rms, 20 * log10(Double(gain)), rmsOut, 100 * Double(limited) / Double(frames * 2),
                 Int(check.length), frames))
}

// Write the manifest plainly (one entry per loop).
var lines = ["{", "  \"sounds\": {"]
let ids = manifest.keys.sorted()
for (n, id) in ids.enumerated() {
    let comma = n == ids.count - 1 ? "" : ","
    lines.append("    \"\(id)\": {\"file\": \"\(id).m4a\", \"overlap\": \(manifest[id]!["overlap"]!), \"gainDB\": 0}\(comma)")
}
lines += ["  }", "}", ""]
try lines.joined(separator: "\n").write(to: out.appendingPathComponent("manifest.json"), atomically: true, encoding: .utf8)
