import XCTest
@testable import FloatingAssistant

final class FaceRigTests: XCTestCase {
    func testSpeechSampleMapsEveryPhone() {
        XCTAssertEqual(SpeechSample.segments.count, 30)
        for segment in SpeechSample.segments {
            XCTAssertNotNil(FaceRig.phones[segment.phone], "Unmapped phoneme \(segment.phone)")
            let mid = FaceRig.sample(segments: SpeechSample.segments, time: (segment.start + segment.end) * 0.5)
            XCTAssertEqual(mid.phone, segment.phone)
            XCTAssertEqual(mid.viseme, FaceRig.phones[segment.phone])
        }
    }

    func testDiphthongChangesShapeWithinPhone() {
        let diphthong = SpeechSample.segments.first { $0.phone == "ow" }!
        let before = FaceRig.sample(
            segments: SpeechSample.segments,
            time: diphthong.start + (diphthong.end - diphthong.start) * 0.25
        ).pose
        let after = FaceRig.sample(
            segments: SpeechSample.segments,
            time: diphthong.start + (diphthong.end - diphthong.start) * 0.75
        ).pose
        XCTAssertGreaterThan(after.round, before.round)
    }

    func testOpenMouthAndBlinkEnvelope() {
        let upper = FaceRig.weights(for: SIMD4(0, 0.30, 0.3, 0.5))
        let lower = FaceRig.weights(for: SIMD4(0, 0.33, 0.3, 0.5))
        let openUpper = FaceRig.deformedVertex(weights: upper, pose: FaceRig.viseme(named: "AA"), blink: 0, smile: 0)
        let openLower = FaceRig.deformedVertex(weights: lower, pose: FaceRig.viseme(named: "AA"), blink: 0, smile: 0)
        XCTAssertGreaterThan(openLower.position.y - openUpper.position.y, 0.065)
        XCTAssertLessThan(openLower.position.y - openUpper.position.y, 0.105)

        let aperture = FaceRig.deformedVertex(
            weights: FaceRig.weights(for: SIMD4(0, 0.313, 0.3, 0.5)),
            pose: FaceRig.viseme(named: "AA"),
            blink: 0,
            smile: 0
        )
        XCTAssertLessThan(aperture.alpha, 0.3)

        XCTAssertEqual(FaceRig.blinkEnvelope(0), 0)
        XCTAssertEqual(FaceRig.blinkEnvelope(0.09), 1)
        XCTAssertEqual(FaceRig.blinkEnvelope(0.255), 0)
        XCTAssertEqual(FaceRig.reserves().count, 354)
    }

    func testJawAdvancesSmoothly() {
        let first = FaceRig.advance(current: .rest, destination: FaceRig.viseme(named: "AA"), dt: 1 / 60, intensity: 0.85)
        XCTAssertGreaterThan(first.jaw, 0)
        XCTAssertLessThan(first.jaw, FaceRig.viseme(named: "AA").jaw * 0.3)
    }
}
