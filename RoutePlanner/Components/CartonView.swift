//
//  CartonView.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI

/// Isometric cardboard box. Its look tells what happened to the parcel.
struct CartonView: View {
    let mark: ReceiptMark?
    var size = Metrics.carton

    var body: some View {
        Canvas { context, canvas in
            let width = canvas.width, height = canvas.height
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: width * x, y: height * y) }
            func shape(_ points: [CGPoint]) -> Path {
                Path { path in
                    path.addLines(points)
                    path.closeSubpath()
                }
            }
            let top = shape([point(0.5, 0.03), point(0.97, 0.26), point(0.5, 0.5), point(0.03, 0.26)])
            let left = shape([point(0.03, 0.26), point(0.5, 0.5), point(0.5, 0.98), point(0.03, 0.74)])
            let right = shape([point(0.5, 0.5), point(0.97, 0.26), point(0.97, 0.74), point(0.5, 0.98)])

            if mark == .missing {
                for face in [top, left, right] {
                    context.stroke(face, with: .color(Theme.textSecondary), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                }
                return
            }
            context.fill(top, with: .color(Theme.cartonTop))
            context.fill(left, with: .color(Theme.cartonFront))
            context.fill(right, with: .color(Theme.cartonSide))
            context.fill(shape([point(0.22, 0.17), point(0.31, 0.12), point(0.78, 0.355), point(0.69, 0.4)]), with: .color(Theme.cartonTape))
            context.fill(shape([point(0.69, 0.4), point(0.78, 0.355), point(0.78, 0.5), point(0.69, 0.545)]), with: .color(Theme.cartonTape))
            if mark == .damaged {
                var crack = Path()
                crack.addLines([point(0.2, 0.36), point(0.3, 0.52), point(0.18, 0.6), point(0.34, 0.86)])
                context.stroke(crack, with: .color(Theme.danger), style: StrokeStyle(lineWidth: width * 0.07, lineJoin: .round))
            }
        }
        .frame(width: size, height: size * 1.04)
        .accessibilityHidden(true)
    }
}

extension ReceiptMark {
    var title: String {
        switch self {
        case .arrived: "Приехал"
        case .damaged: "Повреждён"
        case .missing: "Не приехал"
        }
    }

    var symbol: String {
        switch self {
        case .arrived: "checkmark"
        case .damaged: "bolt.fill"
        case .missing: "minus"
        }
    }

    var color: Color {
        switch self {
        case .arrived: Theme.money
        case .damaged: Theme.danger
        case .missing: Theme.textPrimary
        }
    }
}

struct MarkBadge: View {
    let mark: ReceiptMark
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: mark.symbol)
            .font(.system(size: size * 0.5, weight: .heavy))
            .foregroundStyle(mark == .missing ? Theme.background : Theme.onAccent)
            .frame(width: size, height: size)
            .background(mark.color, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Choose a stamp, then tap the boxes. Used when a batch is received and again at the depot.
struct ReceivingBoard: View {
    let orders: [ShopOrder]
    @Binding var marks: [UUID: ReceiptMark]
    @State private var stamp = ReceiptMark.arrived
    @State private var turned: UUID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: Metrics.spacingL) {
            HStack(spacing: Metrics.spacingS) {
                ForEach(ReceiptMark.allCases, id: \.self) { stampButton($0) }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Metrics.spacingM)], spacing: Metrics.spacingM) {
                ForEach(orders) { box($0) }
            }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: marks)
    }

    private func stampButton(_ mark: ReceiptMark) -> some View {
        Button {
            stamp = mark
        } label: {
            VStack(spacing: Metrics.spacingXS) {
                HStack(spacing: Metrics.spacingS) {
                    MarkBadge(mark: mark, size: 24)
                    Text(marks.values.filter { $0 == mark }.count, format: .number).font(Typography.title.monospacedDigit())
                }
                Text(mark.title).font(Typography.small.weight(.semibold))
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: Metrics.workButtonHeight)
            .background(Theme.surface, in: .rect(cornerRadius: Metrics.radiusM))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.radiusM).strokeBorder(stamp == mark ? Theme.textPrimary : .clear, lineWidth: 3)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(stamp == mark ? .isSelected : [])
        .accessibilityHint("Затем нажимай на коробки")
    }

    private func box(_ order: ShopOrder) -> some View {
        let mark = marks[order.id]
        return Button {
            marks[order.id] = stamp
            guard !reduceMotion else { return }
            turned = order.id
            withAnimation(Motion.stamp) { turned = nil }
        } label: {
            VStack(spacing: Metrics.spacingXS) {
                CartonView(mark: mark)
                    .scaleEffect(turned == order.id ? 0.7 : 1)
                    .rotation3DEffect(.degrees(turned == order.id ? 160 : 0), axis: (0, 1, 0))
                Text(order.displayName).font(Typography.captionStrong).lineLimit(2)
                Text(order.amount.text).font(Typography.small.monospacedDigit()).foregroundStyle(Theme.textSecondary)
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.vertical, Metrics.spacingM)
            .frame(maxWidth: .infinity)
            .background(Theme.surface, in: .rect(cornerRadius: Metrics.radiusL))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.radiusL).strokeBorder(mark?.color ?? .clear, lineWidth: 3)
            }
            .overlay(alignment: .topTrailing) {
                if let mark { MarkBadge(mark: mark).padding(Metrics.spacingS) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(order.displayName), \(order.amount.text) сомони")
        .accessibilityValue(mark?.title ?? "Не отмечен")
        .accessibilityHint("Поставить отметку «\(stamp.title)»")
    }
}
