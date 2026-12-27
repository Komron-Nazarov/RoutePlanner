//
//  PointPicker.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftUI

/// The map moves under a pin in the middle of the screen.
struct PointPicker: View {
    let title: String
    let start: Coordinate?
    let onPick: (Coordinate) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var center: Coordinate?
    @State private var street: String?
    @State private var camera: CameraCommand?

    var body: some View {
        ZStack {
            CityMapView(scene: CityScene(), camera: camera, onCenter: { center = $0 })
                .accessibilityLabel("Карта, точка в центре экрана")
                .accessibilityHint("Двигай карту, чтобы поставить точку")
            VStack(spacing: 0) {
                StopBadge(kind: .delivery, size: Metrics.bigBadge)
                Rectangle().fill(Theme.textPrimary).frame(width: 3, height: 26)
            }
            .offset(y: -(Metrics.bigBadge + 26) / 2)
            .shadow(color: .black.opacity(0.25), radius: 4, y: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .overlay(alignment: .topLeading) { MapCredit().padding(Metrics.spacingS) }
        .bottomActions {
            VStack(alignment: .leading, spacing: Metrics.spacingM) {
                Text(street ?? "Двигай карту под точку")
                    .font(Typography.bodyStrong)
                    .foregroundStyle(Theme.textPrimary)
                Button {
                    guard let center else { return }
                    onPick(center)
                    dismiss()
                } label: {
                    Label("Точка здесь", systemImage: "checkmark")
                }
                .buttonStyle(.filled(.delivery))
                .disabled(center == nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            let point = start ?? DemoData.shop
            center = point
            camera = CameraCommand(move: .pick(point))
        }
        .task(id: center) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let center else { return }
            street = await RoadStore.shared.street(near: center)
        }
    }
}

struct MapCredit: View {
    var body: some View {
        Link(destination: URL(string: "https://www.openstreetmap.org/copyright")!) {
            Text("© OpenStreetMap, Overture Maps")
                .font(.caption2)
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, Metrics.spacingS)
                .padding(.vertical, Metrics.spacingXS)
                .background(Theme.surface.opacity(0.8), in: .capsule)
        }
    }
}
