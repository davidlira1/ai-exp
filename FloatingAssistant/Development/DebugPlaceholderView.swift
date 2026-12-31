import SwiftUI

/// Temporary development window used until the full control panel lands in Milestone 6.
struct DebugPlaceholderView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Development Controls")
                .font(.title2.weight(.semibold))
            Text("The live visualization controls will be added after the Metal renderer, state system, and shape morphing are in place.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Text("Milestone 1 is limited to the transparent floating window.")
                .font(.callout)
        }
        .padding(24)
        .frame(minWidth: 360, minHeight: 180, alignment: .topLeading)
    }
}
