import Foundation
import MurmuraCore
import Testing
@testable import Murmura

/// Acceptance journey 2, measured: every bundled loop, prepared the way the app prepares it, has no seam.
@Suite(.serialized) struct BundledLoopTests {
    nonisolated static let recorded: [String] = Catalog.all.compactMap {
        if case let .recording(resource) = $0.source { return resource } else { return nil }
    }

    @Test func everyRecordedSoundHasAFileAndAManifestEntry() {
        for resource in Self.recorded {
            let entry = SoundManifest.bundled.sounds[resource]
            #expect(entry != nil, "\(resource) is missing from Sounds/manifest.json")
            if let entry, let folder = SoundManifest.soundsFolder {
                #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent(entry.file).path), "\(resource)")
            }
        }
    }

    @Test(arguments: recorded)
    func loopIsSeamless(_ resource: String) async throws {
        let loop = try await LoopCache.shared.loop(resource)
        #expect(loop.frames > Int(44_100 * 55), "\(resource) loops are at least about a minute long")
        let report = SeamMetrics.analyze(loop)
        #expect(report.isSeamless, "\(resource): seam step \(report.seamStep), typical \(report.typicalStep)")
        #expect(report.isEvenAcrossSeam,
                "\(resource): \(report.loudnessJumpDB) dB change at the seam, the recording's own 99th percentile is \(report.typicalJumpDB) dB")
        // A loop that starts or ends in near-silence would sound like a gap.
        #expect(report.rmsAfter > report.medianRMS * 0.2 && report.rmsBefore > report.medianRMS * 0.2, "\(resource): quiet seam")
    }

    @Test func preparedLoopsAreReusedAndMapped() async throws {
        let a = try await LoopCache.shared.loop("rain")
        let b = try await LoopCache.shared.loop("rain")
        #expect(a === b)
        #expect(LoopCache.isPrepared("rain"))
    }
}
