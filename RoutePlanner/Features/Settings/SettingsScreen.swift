import SwiftUI

struct SettingsScreen: View {
    let viewModel: PickingViewModel
    @Bindable var settings: AppSettings
    @Binding var path: [Screen]

    @State private var asksToReplaceOrder = false

    var body: some View {
        Form {
            section("Склад") {
                Picker("Размер клетки", selection: $settings.cellSize) {
                    ForEach(AppSettings.cellSizes, id: \.self) { Text(Format.meters($0)) }
                }
                Picker("Скорость сборщика", selection: $settings.speed) {
                    ForEach(AppSettings.speeds, id: \.self) { Text("\(Format.number($0)) м/с") }
                }
                Picker("Алгоритм", selection: $settings.algorithm) {
                    ForEach(RouteAlgorithm.allCases, id: \.self) { Text($0.title) }
                }
            }
            section("Вид") {
                Picker("Тема", selection: $settings.theme) {
                    ForEach(AppTheme.allCases, id: \.self) { Text($0.title) }
                }
                Picker("Вид по умолчанию", selection: $settings.defaultView) {
                    ForEach(WarehouseViewMode.allCases, id: \.self) { Text($0.title) }
                }
                Toggle("Анимация маршрута", isOn: $settings.animatesRoute)
                    .tint(Theme.collected)
            }
            section("Данные, тестовые") {
                LabeledContent("Тестовый склад") {
                    Text("Склад А").foregroundStyle(Theme.textSecondary)
                }
                Button("Новый случайный заказ") {
                    if viewModel.isPicking {
                        asksToReplaceOrder = true
                    } else {
                        replaceOrder()
                    }
                }
                .confirmationDialog(
                    "Текущая сборка будет сброшена",
                    isPresented: $asksToReplaceOrder,
                    titleVisibility: .visible
                ) {
                    Button("Сбросить и создать заказ", role: .destructive, action: replaceOrder)
                    Button("Отмена", role: .cancel) {}
                }
            }
            section("О приложении") {
                HStack(spacing: Metrics.spacingM) {
                    AppIconMark(size: Metrics.aboutIcon)
                    VStack(alignment: .leading) {
                        Text(AppInfo.displayName)
                            .font(Typography.headline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(AppInfo.signature) · версия \(AppInfo.version)")
                            .font(Typography.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Настройки")
        .onChange(of: settings.defaultView) { viewModel.viewMode = settings.defaultView }
    }

    // The system header gray is too light on this background.
    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        Section {
            content()
        } header: {
            Text(title).foregroundStyle(Theme.textSecondary)
        }
        .listRowBackground(Theme.surface)
    }

    private func replaceOrder() {
        viewModel.replaceOrder(with: .random(number: viewModel.order.number + 1))
        path = []
    }
}
