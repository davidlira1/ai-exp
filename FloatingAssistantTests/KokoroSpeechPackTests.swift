import Foundation
import XCTest
@testable import FloatingAssistant

final class KokoroSpeechPackTests: XCTestCase {
    private func decode(
        voice: String = "af_bella", duration: Double = 0.3,
        secondStart: Double = 0.1
    ) throws -> KokoroSpeechPack {
        let data = try JSONSerialization.data(withJSONObject: [
            "schemaVersion": 1,
            "provider": "Kokoro-82M",
            "voice": voice,
            "text": "Test",
            "duration": duration,
            "segments": [
                ["phone": "pau", "start": 0.0, "end": 0.1],
                ["phone": "aa", "start": secondStart, "end": 0.3],
            ],
            "audioBase64": Data(repeating: 0, count: 44).base64EncodedString(),
        ])
        return try JSONDecoder().decode(KokoroSpeechPack.self, from: data)
    }

    func testDecodeAndValidateDynamicSpeechTiming() throws {
        let pack = try decode()
        try pack.validate(voice: .bella, text: "Test")
        XCTAssertEqual(pack.audioBase64.count, 44)
        XCTAssertEqual(FaceRig.sample(segments: pack.segments, time: 0.2).phone, "aa")
    }

    func testRejectMismatchedVoiceTextDurationAndTimeline() throws {
        XCTAssertThrowsError(try decode(voice: "af_heart").validate(voice: .bella, text: "Test"))
        XCTAssertThrowsError(try decode().validate(voice: .bella, text: "Other text"))
        XCTAssertThrowsError(try decode(duration: 0.5).validate(voice: .bella, text: "Test"))
        XCTAssertThrowsError(try decode(secondStart: 0.15).validate(voice: .bella, text: "Test"))
    }
}
