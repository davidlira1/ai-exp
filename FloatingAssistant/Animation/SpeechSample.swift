import Foundation

struct SpeechSegment: Codable, Equatable, Sendable {
    var phone: String
    var start: Float
    var end: Float
}

enum SpeechSample {
    static let text = "Hello. I am here. How can I help you today?"
    static let segments: [SpeechSegment] = [
        SpeechSegment(phone: "pau", start: 0.0, end: 0.16378),
        SpeechSegment(phone: "hh", start: 0.16378, end: 0.25529),
        SpeechSegment(phone: "ax", start: 0.25529, end: 0.30387),
        SpeechSegment(phone: "l", start: 0.30387, end: 0.54738),
        SpeechSegment(phone: "ow", start: 0.54738, end: 0.66097),
        SpeechSegment(phone: "pau", start: 0.66097, end: 0.87495),
        SpeechSegment(phone: "ay", start: 0.87495, end: 1.04394),
        SpeechSegment(phone: "ae", start: 1.04394, end: 1.1112),
        SpeechSegment(phone: "m", start: 1.1112, end: 1.2022),
        SpeechSegment(phone: "hh", start: 1.2022, end: 1.28427),
        SpeechSegment(phone: "ih", start: 1.28427, end: 1.35949),
        SpeechSegment(phone: "r", start: 1.35949, end: 1.44819),
        SpeechSegment(phone: "pau", start: 1.44819, end: 1.55258),
        SpeechSegment(phone: "hh", start: 1.55258, end: 1.64338),
        SpeechSegment(phone: "aw", start: 1.64338, end: 1.75384),
        SpeechSegment(phone: "k", start: 1.75384, end: 1.85309),
        SpeechSegment(phone: "ae", start: 1.85309, end: 1.94069),
        SpeechSegment(phone: "n", start: 1.94069, end: 2.00003),
        SpeechSegment(phone: "ay", start: 2.00003, end: 2.14048),
        SpeechSegment(phone: "hh", start: 2.14048, end: 2.18211),
        SpeechSegment(phone: "eh", start: 2.18211, end: 2.25362),
        SpeechSegment(phone: "l", start: 2.25362, end: 2.35837),
        SpeechSegment(phone: "p", start: 2.35837, end: 2.45771),
        SpeechSegment(phone: "y", start: 2.45771, end: 2.50482),
        SpeechSegment(phone: "uw", start: 2.50482, end: 2.61764),
        SpeechSegment(phone: "t", start: 2.61764, end: 2.68994),
        SpeechSegment(phone: "ax", start: 2.68994, end: 2.72161),
        SpeechSegment(phone: "d", start: 2.72161, end: 2.7728),
        SpeechSegment(phone: "ey", start: 2.7728, end: 3.03398),
        SpeechSegment(phone: "pau", start: 3.03398, end: 3.28492)
    ]

    static var duration: Float { segments.last?.end ?? 0 }
}
