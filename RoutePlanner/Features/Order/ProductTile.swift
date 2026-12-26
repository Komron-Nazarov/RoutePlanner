import SwiftUI

struct ProductTile: View {
    let product: Product

    @ScaledMetric private var size = Metrics.productTile

    private static let symbols = [
        "TWS-01": "airpods.gen3",
        "UC-2M": "cable.connector",
        "PB-20K": "battery.100",
        "CS-IP15": "iphone",
        "CH-30W": "powerplug.fill",
        "SW-05": "applewatch",
        "SP-MINI": "hifispeaker.fill",
        "SG-61": "shield.fill"
    ]

    var body: some View {
        Image(systemName: Self.symbols[product.sku] ?? "shippingbox.fill")
            .font(Typography.headline)
            .foregroundStyle(Theme.textSecondary)
            .frame(width: size, height: size)
            .background(Theme.surfaceSecondary, in: .rect(cornerRadius: Metrics.radiusS))
            .accessibilityHidden(true)
    }
}
