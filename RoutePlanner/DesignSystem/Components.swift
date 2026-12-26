import SwiftUI

struct FilledButtonStyle: ButtonStyle {
    enum Kind {
        case primary, success, secondary
    }

    var kind = Kind.primary
    var height = Metrics.buttonHeight

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.button)
            .multilineTextAlignment(.center)
            .foregroundStyle(kind == .secondary ? Theme.textPrimary : Theme.onAccent)
            .padding(.horizontal, Metrics.spacingM)
            .padding(.vertical, Metrics.spacingS)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(background, in: .rect(cornerRadius: Metrics.radiusM))
            .opacity(isEnabled ? 1 : Metrics.disabledOpacity)
            .opacity(configuration.isPressed ? Metrics.pressedOpacity : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }

    private var background: Color {
        switch kind {
        case .primary: Theme.route
        case .success: Theme.collected
        case .secondary: Theme.surfaceSecondary
        }
    }
}

extension View {
    func card() -> some View {
        padding(Metrics.spacingL)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: Metrics.radiusL))
    }

    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
    }

    func readableWidth() -> some View {
        frame(maxWidth: Metrics.contentWidth)
            .frame(maxWidth: .infinity)
    }

    func bottomActions(@ViewBuilder _ actions: () -> some View) -> some View {
        safeAreaInset(edge: .bottom) {
            actions()
                .padding(.horizontal, Metrics.spacingL)
                .padding(.vertical, Metrics.spacingM)
                .readableWidth()
                .background(Theme.background)
        }
    }
}

// Goes to two lines when the text is too large to fit next to the value.
struct ValueRow: View {
    let title: String
    let value: String
    var valueColor = Theme.textPrimary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                label
                Spacer(minLength: Metrics.spacingM)
                number
            }
            VStack(alignment: .leading) {
                label
                number
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var label: some View {
        Text(title)
            .font(Typography.caption)
            .foregroundStyle(Theme.textSecondary)
    }

    private var number: some View {
        Text(value)
            .font(Typography.captionStrong.monospacedDigit())
            .foregroundStyle(valueColor)
    }
}

struct Bar: View {
    let fraction: Double
    var color = Theme.route
    var height = Metrics.progressBar

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(color)
                .frame(width: proxy.size.width * min(max(fraction, 0), 1))
        }
        .frame(height: height)
        .background(Theme.surfaceSecondary, in: .capsule)
        .accessibilityHidden(true)
    }
}

// Short fact on top of the picture, like "Было 153 м".
struct ValueChip: View {
    let title: String
    let value: String
    var valueColor = Theme.textPrimary

    var body: some View {
        HStack(spacing: Metrics.spacingS) {
            Text(title).foregroundStyle(Theme.textSecondary)
            Text(value)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(valueColor)
        }
        .font(Typography.caption)
        .padding(.horizontal, Metrics.spacingM)
        .padding(.vertical, Metrics.spacingS)
        .background(Theme.surface, in: .rect(cornerRadius: Metrics.radiusM))
        .accessibilityElement(children: .combine)
    }
}
