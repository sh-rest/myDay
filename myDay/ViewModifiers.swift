import SwiftUI

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .fill(Color(.secondarySystemBackground))
            )
    }
}

extension View {
    func card() -> some View {
        modifier(CardModifier())
    }

    /// Trailing-edge fade: opaque through most of the content, fading to
    /// transparent over the last ~4% as a "more to the right" affordance.
    func trailingFadeMask() -> some View {
        mask(
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0.0),
                    .init(color: .black, location: 0.96),
                    .init(color: .black.opacity(0), location: 1.0)
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        )
    }
}
