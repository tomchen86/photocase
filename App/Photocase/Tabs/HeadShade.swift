#if os(iOS)
    import SwiftUI

    /// What is between the grid of a narrow window and its title, its buttons, and the time, without an edge. It tones photos
    /// down, so that white text can be read over a white one (BROWSE-63.1), and hides anything else.
    struct HeadShade: View {
        /// What the bars cover.
        let height: CGFloat
        let isOverPhotos: Bool

        var body: some View {
            ZStack(alignment: .top) {
                shade(Color(.systemBackground), [1, 0.95, 0.7, 0]).frame(height: height).opacity(isOverPhotos ? 0 : 1)
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                        .mask { shade(.black, [1, 1, 0.6, 0]) }
                    shade(.black, [0.45, 0.4, 0.2, 0])
                }
                .frame(height: height * 1.3).opacity(isOverPhotos ? 1 : 0)
            }
            .animation(.easeOut(duration: 0.2), value: isOverPhotos)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

        private func shade(_ color: Color, _ opacities: [Double]) -> LinearGradient {
            LinearGradient(colors: opacities.map(color.opacity), startPoint: .top, endPoint: .bottom)
        }
    }
#endif
