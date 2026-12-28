//
//  TrackingScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import RasonCore
import SwiftUI

/// One order through the client's eyes.
struct TrackingScreen: View {
    enum Example { case alone, overSeller }

    let example: Example?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: TrackingModel
    @State private var camera: CameraCommand?
    @State private var shownVan: Coordinate?
    @State private var isMovedByHand = false

    init(code: TrackingCode, server: any TrackingServer, example: Example? = nil) {
        self.example = example
        _model = State(initialValue: TrackingModel(code: code, server: server))
    }

    var body: some View {
        VStack(spacing: 0) {
            if example != nil { ExampleBar() }
            screen
        }
    }

    private var screen: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .screenBackground()
                .navigationTitle("Мой заказ")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    if example != .alone {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(example == nil ? "Закрыть" : "К продавцу") { dismiss() }
                        }
                    }
                    ToolbarItem(placement: .primaryAction) { RoleTag(role: .client) }
                }
        }
        // In the background the connection is closed, so the battery is not spent on a screen nobody sees.
        .task(id: scenePhase == .background) {
            if scenePhase != .background { await model.follow() }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .loading: ProgressView("Ищем заказ")
        case .failed(let error): failure(error)
        case .ready(let snapshot): order(snapshot)
        }
    }

    private func failure(_ error: TrackingError) -> some View {
        ContentUnavailableView {
            Label(error.title, systemImage: error.symbol)
        } description: {
            Text(error.clientText)
        } actions: {
            Button("Проверить ещё раз") { Task { await model.refresh() } }.buttonStyle(.bordered)
        }
    }

    // MARK: Order

    private func order(_ snapshot: TrackingSnapshot) -> some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    if snapshot.destination != nil {
                        map(snapshot).frame(height: max(220, proxy.size.height * 0.42))
                    }
                    VStack(spacing: Metrics.spacingM) {
                        if model.isOffline { offline }
                        TrackingHeadline(snapshot: snapshot)
                        payment(snapshot)
                        if snapshot.progress.status != .refused, snapshot.progress.status != .postponed {
                            TrackingSteps(status: snapshot.progress.status)
                        }
                    }
                    .padding(Metrics.spacingL)
                    .readableWidth()
                }
            }
            .animation(Motion.screen, value: snapshot.progress)
        }
        .bottomActions {
            if let url = phoneURL(snapshot) {
                Button { openURL(url) } label: { Label("Позвонить в магазин", systemImage: "phone.fill") }
                    .buttonStyle(.filled(.delivery))
            } else {
                Text("Магазин не указал телефон").font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .sensoryFeedback(.success, trigger: snapshot.progress.status) { $0 != $1 }
        .onAppear { show(snapshot) }
        .onChange(of: model.glide) { show(snapshot) }
    }

    private func phoneURL(_ snapshot: TrackingSnapshot) -> URL? {
        let digits = snapshot.shopPhone.filter { $0.isASCII && ($0.isNumber || $0 == "+") }
        return digits.count < 3 ? nil : URL(string: "tel:\(digits)")
    }

    private var offline: some View {
        Label {
            Text("Нет сети. Данные на \((model.checkedAt ?? .now).formatted(date: .omitted, time: .shortened)), обновятся сами.")
        } icon: {
            Image(systemName: "wifi.slash")
        }
        .font(Typography.captionStrong)
        .foregroundStyle(Theme.danger)
        .card()
    }

    private func payment(_ snapshot: TrackingSnapshot) -> some View {
        HStack(spacing: Metrics.spacingM) {
            SquareIcon(symbol: "banknote.fill", fill: Theme.money, ink: Theme.onAccent, size: Metrics.bigBadge)
            VStack(alignment: .leading, spacing: 2) {
                Text(snapshot.amount.text + " сомони").font(Typography.sum).foregroundStyle(Theme.money)
                Text(snapshot.paymentText).font(Typography.caption).foregroundStyle(Theme.textSecondary)
                if !snapshot.shopName.isEmpty {
                    Text("Магазин «\(snapshot.shopName)»").font(Typography.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .card()
    }

    // MARK: Map

    private func map(_ snapshot: TrackingSnapshot) -> some View {
        CityMapView(
            scene: scene(snapshot), camera: camera,
            covered: UIEdgeInsets(top: 0, left: 24, bottom: 0, right: -24),
            onUserMove: { isMovedByHand = true }
        )
        .overlay(alignment: .topLeading) { MapCredit().dynamicTypeSize(...DynamicTypeSize.xLarge).padding(Metrics.spacingM) }
        .overlay(alignment: .bottomTrailing) {
            if isMovedByHand {
                Button("Показать курьера и дом", systemImage: "arrow.up.left.and.arrow.down.right") {
                    isMovedByHand = false
                    shownVan = nil
                    show(snapshot)
                }
                .labelStyle(.iconOnly)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Metrics.mapButton, height: Metrics.mapButton)
                .background(Theme.surface, in: .rect(cornerRadius: 18))
                .padding(Metrics.spacingM)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.glide == nil ? "Карта с вашим домом" : "Карта: курьер и ваш дом")
    }

    private func scene(_ snapshot: TrackingSnapshot) -> CityScene {
        var scene = CityScene()
        if let point = snapshot.destination {
            let state: CityScene.Pin.State = switch snapshot.progress.status {
            case .delivered: .done
            case .refused: .failed
            default: .next
            }
            scene.pins = [.init(id: Self.homePin, kind: .delivery, point: point, state: state)]
        }
        if let glide = model.glide {
            scene.van = .init(legID: glide.id, path: glide.path, boxes: 0, drives: glide.seconds > 0, glide: glide.seconds)
            scene.route = [model.road].compactMap { $0 }
        }
        return scene
    }

    private static let homePin = UUID()

    /// Keeps the van and the house in the frame until the person moves the map.
    private func show(_ snapshot: TrackingSnapshot) {
        guard !isMovedByHand, let home = snapshot.destination else { return }
        let van = model.glide?.path.points.last
        if let van, let shownVan, shownVan.distance(to: van) < max(60, van.distance(to: home) * 0.2) { return }
        shownVan = van
        camera = CameraCommand(move: overview(snapshot))
    }

    private func overview(_ snapshot: TrackingSnapshot) -> CameraMove {
        .overview([model.glide?.path.points.last, snapshot.destination].compactMap { $0 })
    }
}

private struct TrackingHeadline: View {
    let snapshot: TrackingSnapshot

    var body: some View {
        let progress = snapshot.progress
        HStack(alignment: .top, spacing: Metrics.spacingM) {
            SquareIcon(symbol: progress.status.symbol, fill: fill, ink: Theme.onAccent, size: Metrics.bigBadge)
            VStack(alignment: .leading, spacing: Metrics.spacingXS) {
                Text(progress.headline).font(Typography.title).foregroundStyle(Theme.textPrimary)
                if let arrival = progress.arrivalText() {
                    Text(arrival).font(Typography.sum).foregroundStyle(Theme.delivery)
                }
                if let queue = progress.queueText {
                    Text(queue).font(Typography.bodyStrong).foregroundStyle(Theme.textPrimary)
                }
                Text(progress.explanation).font(Typography.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .card()
    }

    private var fill: Color {
        switch snapshot.progress.status {
        case .delivered: Theme.money
        case .refused, .postponed: Theme.danger
        default: Theme.delivery
        }
    }
}

private struct TrackingSteps: View {
    let status: TrackingStatus

    var body: some View {
        let current = TrackingStatus.steps.firstIndex(of: status) ?? 0
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(TrackingStatus.steps.enumerated()), id: \.element) { index, step in
                let isDone = index < current || status == .delivered
                HStack(spacing: Metrics.spacingM) {
                    mark(isDone: isDone, isCurrent: index == current)
                    Text(step.title)
                        .font(index == current ? Typography.headline : Typography.body)
                        .foregroundStyle(index <= current ? Theme.textPrimary : Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(index == current ? "сейчас" : isDone ? "готово" : "ещё впереди")
                if index < TrackingStatus.steps.count - 1 {
                    Capsule()
                        .fill(index < current ? Theme.money : Theme.separator)
                        .frame(width: 3, height: 14)
                        .padding(.leading, 12.5)
                        .padding(.vertical, 2)
                }
            }
        }
        .card()
    }

    private func mark(isDone: Bool, isCurrent: Bool) -> some View {
        Circle()
            .fill(isDone ? Theme.money : isCurrent ? Theme.delivery : Theme.surfaceSecondary)
            .frame(width: 28, height: 28)
            .overlay {
                if isDone {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.onAccent)
                } else if isCurrent {
                    Circle().fill(Theme.onAccent).frame(width: 10, height: 10)
                }
            }
            .accessibilityHidden(true)
    }
}
