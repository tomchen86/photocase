import SwiftUI

/// How the photos fade out under the title, the buttons, and the row of capsules (BROWSE-46.1).
enum TopEdge {
    /// By a gradient of the app's own. Otherwise by the system's soft edge.
    static let isOwn = true
    /// How far below the bars the photos begin to fade.
    static let reach: CGFloat = 16
}

extension View {
    /// Lets the grid fade out at the top.
    /// - Parameter height: Of what the bars cover there.
    func fadesOut(under height: CGFloat) -> some View {
        scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectHidden(TopEdge.isOwn, for: .top)
            .overlay(alignment: .top) {
                if TopEdge.isOwn { Fading().frame(height: height + TopEdge.reach) }
            }
    }
}

/// In the colour of the window. The title has nothing else behind it.
private struct Fading: View {
    var body: some View {
        Rectangle().fill(.background)
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0), .init(color: .black.opacity(0.96), location: 0.5),
                        .init(color: .black.opacity(0.9), location: 0.7),
                        .init(color: .black.opacity(0.76), location: 0.8),
                        .init(color: .black.opacity(0.52), location: 0.88),
                        .init(color: .black.opacity(0.2), location: 0.95), .init(color: .clear, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
