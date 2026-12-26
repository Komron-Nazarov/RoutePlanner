import SwiftUI

struct OnboardingScreen: View {
    let viewModel: PickingViewModel
    let onFinish: () -> Void

    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onFinish) {
                Text("Пропустить")
                    .font(Typography.body)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(minHeight: Metrics.minTapTarget)
                    .padding(.horizontal, Metrics.spacingL)
                    .contentShape(.rect)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)

            TabView(selection: $page) {
                OnboardingPage(
                    title: "Каждый заказ по короткому пути",
                    text: "Маршрут строится по проходам склада, а не по прямой. "
                        + "Сразу видно, сколько метров сборщик сэкономит."
                ) {
                    if let route = viewModel.plan?.twoOpt {
                        WarehouseScene(route: route)
                            .aspectRatio(IsoProjection.aspectRatio, contentMode: .fit)
                    }
                }
                .tag(0)
                OnboardingPage(
                    title: "Шаг за шагом к нужной ячейке",
                    text: "Адрес крупно, полка и количество рядом. Кнопки большие, их можно нажимать в перчатках."
                ) {
                    if let item = viewModel.plan?.twoOpt.items.first {
                        cellPreview(item)
                    }
                }
                .tag(1)
                OnboardingPage(
                    title: "Результат в метрах и минутах",
                    text: "После сборки видно, насколько маршрут короче порядка из заказа. Всё считается без сети."
                ) {
                    if viewModel.plan != nil {
                        savingsPreview
                    }
                }
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            pageDots
        }
        .readableWidth()
        .screenBackground()
        .bottomActions {
            Button(page == Self.pageCount - 1 ? "Начать" : "Продолжить", action: showNext)
                .buttonStyle(FilledButtonStyle())
        }
    }

    private func showNext() {
        guard page < Self.pageCount - 1 else { return onFinish() }
        withAnimation(reduceMotion ? nil : Motion.screen) { page += 1 }
    }

    private var pageDots: some View {
        HStack(spacing: Metrics.spacingS) {
            ForEach(0..<Self.pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == page ? Theme.route : Theme.separator)
                    .frame(width: index == page ? Metrics.pageDotActive : Metrics.pageDot, height: Metrics.pageDot)
            }
        }
        .padding(.vertical, Metrics.spacingM)
        .accessibilityElement()
        .accessibilityLabel("Страница \(page + 1) из \(Self.pageCount)")
    }

    private func cellPreview(_ item: OrderItem) -> some View {
        VStack(alignment: .leading, spacing: Metrics.spacingS) {
            Text(item.product.address.description)
                .font(Typography.cellAddress(Typography.cellAddressSize))
                .foregroundStyle(Theme.textPrimary)
            Text(PickText.location(item.product))
                .font(Typography.bodyStrong)
                .foregroundStyle(Theme.textPrimary)
            Text("\(item.product.name) · \(item.quantity) шт")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private var savingsPreview: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingS) {
            Text(Format.savings(viewModel.savingsPercent))
                .font(Typography.result(Typography.resultSize))
            Text("на \(Format.meters(viewModel.savedMeters)) короче, ≈ \(Format.duration(viewModel.savedSeconds))")
                .font(Typography.headline)
        }
        .foregroundStyle(Theme.onAccent)
        .padding(Metrics.spacingL)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.route, in: .rect(cornerRadius: Metrics.radiusL))
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingPage<Preview: View>: View {
    let title: String
    let text: String
    @ViewBuilder let preview: Preview

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: Metrics.spacingXL) {
                Spacer(minLength: 0)
                preview
                Spacer(minLength: 0)
                description
            }
            ScrollView {
                VStack(spacing: Metrics.spacingL) {
                    preview
                    description
                }
            }
        }
        .padding(.horizontal, Metrics.spacingL)
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: Metrics.spacingM) {
            Text(title)
                .font(Typography.screenTitle)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(Typography.body)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
