import SwiftUI

struct SplashView: View {
    var body: some View {
        VStack(spacing: Metrics.splashSignatureSpacing) {
            AppIconMark(size: Metrics.splashIcon)
            Text(AppInfo.signature)
                .font(Typography.signature)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
    }
}
