#if os(iOS)
    import SwiftUI

    /// What tones the photos down under the title, the buttons, and the time of a narrow window, without an edge, so that
    /// white text can be read over a white photo (BROWSE-63.1).
    struct HeadShade: View {
        /// What the bars cover.
        let height: CGFloat

        var body: some View {
            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.5), location: 0.45),
                    .init(color: .black.opacity(0.26), location: 0.75), .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom
            )
            .frame(height: height * 1.35)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
#endif
