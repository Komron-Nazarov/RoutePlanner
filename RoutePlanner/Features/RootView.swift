import SwiftUI

struct RootView: View {
    @State private var settings: AppSettings
    @State private var viewModel: PickingViewModel
    @State private var showsSplash = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init() {
        let settings = AppSettings()
        _settings = State(initialValue: settings)
        _viewModel = State(initialValue: PickingViewModel(settings: settings))
    }

    var body: some View {
        ZStack {
            if showsSplash {
                SplashView()
            } else if settings.hasSeenOnboarding {
                WarehouseScreen(viewModel: viewModel)
            } else {
                OnboardingScreen(viewModel: viewModel) {
                    withAnimation(reduceMotion ? nil : Motion.screen) {
                        settings.hasSeenOnboarding = true
                    }
                }
            }
        }
        .tint(Theme.route)
        .preferredColorScheme(settings.theme.colorScheme)
        .task(id: viewModel.order) { await viewModel.loadPlan() }
        .task {
            try? await Task.sleep(for: Motion.splashDuration)
            withAnimation(reduceMotion ? nil : Motion.screen) { showsSplash = false }
        }
    }
}
