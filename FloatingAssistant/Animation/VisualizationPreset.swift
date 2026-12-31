import Foundation

enum VisualizationPreset: String, CaseIterable, Identifiable {
    case holographic
    case plasma

    var id: String { rawValue }

    var title: String {
        switch self {
        case .holographic: return "Holographic"
        case .plasma: return "Plasma"
        }
    }

    var shaderValue: Float {
        switch self {
        case .holographic: return 0
        case .plasma: return 1
        }
    }
}
