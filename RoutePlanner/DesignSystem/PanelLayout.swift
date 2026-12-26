import SwiftUI

// Picture on top, panel with the actions attached to the bottom edge.
// When the text is too large for one screen, the same content scrolls.
struct PanelLayout<Picture: View, Panel: View, Actions: View>: View {
    @ViewBuilder let picture: Picture
    @ViewBuilder let panel: Panel
    @ViewBuilder let actions: Actions

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                picture
                VStack(spacing: Metrics.spacingL) {
                    panel
                    actions
                }
                .padding(.horizontal, Metrics.spacingL)
                .padding(.top, Metrics.spacingXL)
                .padding(.bottom, Metrics.spacingS)
                .fixedSize(horizontal: false, vertical: true)
                .readableWidth()
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: Metrics.radiusL, topTrailingRadius: Metrics.radiusL)
                        .fill(Theme.surface)
                        .ignoresSafeArea(edges: .bottom)
                }
            }
            ScrollView {
                VStack(spacing: Metrics.spacingL) {
                    picture
                    panel
                        .card()
                        .padding(.horizontal, Metrics.spacingL)
                        .readableWidth()
                }
            }
            .bottomActions { actions }
        }
        .screenBackground()
    }
}

extension View {
    // Takes all the space above the panel, but never shrinks to nothing when the text is large.
    func pictureFrame() -> some View {
        frame(
            maxWidth: .infinity,
            minHeight: Metrics.pictureHeight,
            idealHeight: Metrics.pictureHeight,
            maxHeight: .infinity
        )
    }
}
