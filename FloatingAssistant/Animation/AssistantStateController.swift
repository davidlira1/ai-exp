import Foundation

enum AssistantActivity: String, CaseIterable, Identifiable {
    case idle
    case listening
    case thinking
    case speaking

    var id: String { rawValue }

    var title: String {
        rawValue.capitalized
    }
}

/// High-level assistant activity. Shape morphing stays independent of this state.
@MainActor
final class AssistantStateController {
    private(set) var activity: AssistantActivity = .idle

    func setActivity(_ activity: AssistantActivity) {
        self.activity = activity
    }
}
