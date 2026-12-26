import SwiftUI

struct StepBadge: View {
    let number: Int
    let status: StepStatus
    let size: CGFloat
    let font: Font
    var isHighlighted = true

    var body: some View {
        symbol
            .font(font)
            .foregroundStyle(foreground)
            .frame(width: size, height: size)
            .background(background, in: .circle)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var symbol: some View {
        switch status {
        case .collected: Image(systemName: "checkmark")
        case .skipped: Image(systemName: "forward.fill")
        case .pending, .current: Text("\(number)")
        }
    }

    private var foreground: Color {
        switch status {
        case .collected, .current: Theme.onAccent
        case .skipped: Theme.surface
        case .pending: isHighlighted ? Theme.onAccent : Theme.surface
        }
    }

    private var background: Color {
        switch status {
        case .collected: Theme.collected
        case .current: Theme.route
        case .skipped: Theme.textSecondary
        case .pending: isHighlighted ? Theme.route : Theme.textPrimary
        }
    }
}
