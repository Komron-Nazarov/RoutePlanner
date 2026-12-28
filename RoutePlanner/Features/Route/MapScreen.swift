//
//  MapScreen.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

import RasonCore
import SwiftData
import SwiftUI

struct MapScreen: View {
    @Environment(Dispatcher.self) private var dispatcher
    @Environment(SellerNavigation.self) private var navigation
    @Environment(AppSettings.self) private var settings
    @Query(filter: #Predicate<WorkDay> { $0.closedAt == nil }, sort: \WorkDay.createdAt, order: .reverse) private var days: [WorkDay]
    @Query(sort: \ShopOrder.createdAt) private var orders: [ShopOrder]
    @Query(sort: \Shipment.expectedAt) private var shipments: [Shipment]

    @State private var camera: CameraCommand?
    @State private var isFlat = false
    @State private var isFollowing = false
    @State private var isExpanded = false
    @State private var metresLeft: Double?
    @State private var panelHeight: CGFloat = 0
    @State private var tabBarHeight: CGFloat = 0
    @State private var topBarBottom: CGFloat = 0
    @State private var mapBottom: CGFloat = 0
    @State private var gates: [UUID: Coordinate] = [:]
    @State private var sheet: Sheet?
    @State private var failure: String?
    @State private var watched: ShopOrder?

    enum Sheet: Identifiable {
        case start, count, receive(Shipment), order(ShopOrder)

        var id: String {
            switch self {
            case .start: "start"
            case .count: "count"
            case .receive(let shipment): shipment.id.uuidString
            case .order(let order): order.id.uuidString
            }
        }
    }

    private static let shopPin = UUID()

    private var day: WorkDay? { days.first }
    private var isDriving: Bool { day?.isDriving == true }
    private var currentStop: RouteStop? { day?.isAtStop == true ? day?.nextStop : nil }
    private var hasDraft: Bool { day?.startedAt == nil && day?.nextStop != nil }
    private var ready: [ShopOrder] { orders.filter(\.isReady) }
    private var toReceive: [Shipment] { shipments.filter(\.isWaitingForCheck) }
    private var next: NextAction { WorkState(hasShop: dispatcher.shop != nil, day: day, orders: orders, shipments: shipments).next }
    private var hint: ExampleHint? {
        guard dispatcher.isDemo else { return nil }
        return .current(next: next, isAtStop: day?.isAtStop == true, stop: day?.nextStop?.kind, seen: settings.seenHints)
    }

    var body: some View {
        NavigationStack {
            map
                .ignoresSafeArea()
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { mapBottom = $0 }
                // The bars stop growing at some point, or the map would have no room left.
                .overlay(alignment: .top) { topBar.dynamicTypeSize(...DynamicTypeSize.xLarge) }
                .overlay(alignment: .bottomTrailing) {
                    mapButtons.padding(.trailing, Metrics.spacingM).padding(.bottom, panelHeight + Metrics.spacingM)
                }
                .overlay(alignment: .bottomLeading) {
                    clientButton.padding(.leading, Metrics.spacingM).padding(.bottom, panelHeight + Metrics.spacingM)
                }
                .overlay(alignment: .bottom) { panel.dynamicTypeSize(...DynamicTypeSize.xxLarge) }
                .toolbar(.hidden, for: .navigationBar)
                .sheet(item: $sheet) { content($0) }
                .fullScreenCover(item: $watched) { order in
                    if let code = order.trackingCode.flatMap({ TrackingCode($0) }) { ClientEyes(order: order, code: code) }
                }
                .errorAlert($failure)
        }
        .task(id: shipments.compactMap(\.depot)) { await findGates() }
        .onAppear {
            if camera == nil { showAll() }
            buildIfAsked()
        }
        .onChange(of: navigation.wantsRoute) { buildIfAsked() }
        // The moment has passed, so the hint has done its work.
        .onChange(of: hint) { old, _ in if let old { settings.seenHints.insert(old.rawValue) } }
        .onChange(of: dispatcher.legID) { moveOn() }
        .onChange(of: currentStop?.id) { showStop() }
        .onChange(of: ready.map(\.id)) { if day?.nextStop == nil { showAll() } }
        .sensoryFeedback(.success, trigger: day?.isAtStop) { _, isAtStop in isAtStop == true }
        .sensoryFeedback(.impact, trigger: dispatcher.legID)
    }

    // MARK: Map

    private var map: some View {
        CityMapView(
            scene: scene, camera: camera, toss: dispatcher.toss, covered: UIEdgeInsets(top: topBarBottom, left: 0, bottom: panelHeight + tabBarHeight, right: 0),
            onPin: open, onDepot: { if let shipment = toReceive.first { sheet = .receive(shipment) } },
            onDrive: { metresLeft = $0 },
            onArrive: dispatcher.arrive,
            onUserMove: { isFollowing = false }
        )
        .accessibilityElement()
        .accessibilityLabel("Карта Душанбе")
        .accessibilityValue(mapDescription)
    }

    /// What is left of the map between the bars. Little on a small phone.
    private var freeHeight: CGFloat { mapBottom - tabBarHeight - panelHeight - topBarBottom }

    private var mapDescription: String {
        if let stop = day?.nextStop, isDriving { return "Следующая точка: \(stop.title)" }
        return "Готово к доставке: \(Format.orders(ready.count))"
    }

    private var scene: CityScene {
        var scene = CityScene(isFlat: isFlat && !isDriving, showsLocation: settings.showsLocation && !dispatcher.isDemo)
        if let day, day.nextStop != nil {
            scene.pins = day.route.enumerated().map { index, stop in pin(stop, number: index + 1, in: day) }
            scene.route = dispatcher.legs
            if let start = dispatcher.courierOnRoad {
                let isMoving = isDriving && !day.isAtStop
                scene.van = CityScene.Van(
                    legID: dispatcher.legID,
                    path: isMoving ? dispatcher.legs.first ?? RoadPath([start]) : RoadPath([start]),
                    boxes: day.boxesInVan,
                    drives: isMoving && dispatcher.isDemo && !dispatcher.legs.isEmpty
                )
            }
            if isDriving { scene.target = scene.pins.first { $0.state == .next } }
        } else {
            scene.pins = ready.compactMap { order in
                order.point.map { CityScene.Pin(id: order.id, kind: .delivery, point: $0) }
            }
            if let shop = dispatcher.shop { scene.pins.append(.init(id: Self.shopPin, kind: .dropOff, point: shop)) }
            for shipment in shipments where !toReceive.isEmpty && toReceive.contains(shipment) {
                if let depot = shipment.depot { scene.pins.append(.init(id: shipment.id, kind: .pickup, point: depot, state: .next)) }
            }
        }
        scene.depots = depots
        return scene
    }

    private func pin(_ stop: RouteStop, number: Int, in day: WorkDay) -> CityScene.Pin {
        let state: CityScene.Pin.State = if stop.finishedAt != nil {
            stop.order?.delivery == .refused ? .failed : .done
        } else {
            isDriving && stop === day.nextStop ? .next : .open
        }
        return CityScene.Pin(id: stop.id, kind: stop.kind, point: stop.coordinate, number: number, state: state)
    }

    /// One yard per depot point, with a box for every parcel still there.
    private var depots: [CityScene.Depot] {
        let arrived = shipments.filter { $0.hasArrived && $0.depot != nil }
        return Dictionary(grouping: arrived) { $0.depot! }.map { point, batch in
            let parcels = batch.flatMap(\.orders)
            let damaged = parcels.filter { $0.availability == .damaged }.count
            let waiting = parcels.filter { $0.availability == .atDepot || $0.availability == .inTransit }.count
            let gate = batch.compactMap { gates[$0.id] }.first
            return CityScene.Depot(
                point: point, heading: gate.map(point.heading(to:)) ?? 0,
                boxes: waiting + damaged, damaged: damaged, hasBuilding: dispatcher.isDemo
            )
        }
        .sorted { $0.point.longitude < $1.point.longitude }
    }

    private func findGates() async {
        for shipment in shipments {
            if let depot = shipment.depot { gates[shipment.id] = await RoadStore.shared.road(near: depot) }
        }
    }

    // MARK: Camera

    private func showAll() {
        isFollowing = false
        var points = dispatcher.legs.flatMap(\.points) + (day?.ahead.map(\.coordinate) ?? [])
        if points.isEmpty {
            points = ready.compactMap(\.point) + toReceive.compactMap(\.depot) + [dispatcher.shop].compactMap { $0 }
        }
        camera = CameraCommand(move: points.isEmpty ? .look(DemoData.shop) : .overview(points))
    }

    private func moveOn() {
        metresLeft = nil
        guard isDriving else { return showAll() }
        isFollowing = true
        let isLoading = dispatcher.toss?.isLoading == true
        Task {
            // The camera waits until the boxes are in the van.
            if isLoading { try? await Task.sleep(for: .seconds(1.1)) }
            if day?.isAtStop == false { camera = CameraCommand(move: .follow) }
        }
    }

    /// Runs on arrival and also when an undo brings the courier back to a stop.
    private func showStop() {
        if isFollowing, let stop = currentStop { camera = CameraCommand(move: .stop(stop.coordinate)) }
    }

    private func open(_ id: UUID) {
        if let shipment = toReceive.first(where: { $0.id == id }) {
            sheet = .receive(shipment)
        } else if let order = orders.first(where: { $0.id == id }) ?? day?.stops.first(where: { $0.id == id })?.order {
            sheet = .order(order)
        } else if let stop = day?.stops.first(where: { $0.id == id }) {
            look(at: stop)
        }
    }

    private func look(at stop: RouteStop) {
        isFollowing = false
        camera = CameraCommand(move: .look(stop.coordinate))
    }

    private func buildIfAsked() {
        guard navigation.wantsRoute else { return }
        navigation.wantsRoute = false
        build()
    }

    private func build() {
        Task {
            do {
                try await dispatcher.buildRoute()
                showAll()
            } catch {
                failure = error.localizedDescription
            }
        }
    }

    // MARK: Overlays

    private var topBar: some View {
        VStack(alignment: .trailing, spacing: Metrics.spacingS) {
            HStack {
                RoleChip(role: .seller).shadow(color: .black.opacity(0.16), radius: 8, y: 4)
                Spacer()
                MapCredit()
            }
            if let day, isDriving { RouteProgressBar(day: day) }
        }
        .padding(.horizontal, Metrics.spacingM)
        .padding(.top, Metrics.spacingXS)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { topBarBottom = $0 }
    }

    /// On the road the map is small, so there is one button that switches between the van and the whole route.
    private var mapButtons: some View {
        VStack(spacing: Metrics.spacingS) {
            if isDriving, !isFollowing {
                mapButton("Следить за курьером", symbol: "location") {
                    isFollowing = true
                    camera = CameraCommand(move: .follow)
                }
            } else {
                if !isDriving, freeHeight > 2 * Metrics.mapButton + Metrics.spacingXL {
                    mapButton(isFlat ? "Объёмный вид" : "Плоский вид", symbol: isFlat ? "view.3d" : "view.2d") {
                        isFlat.toggle()
                        showAll()
                    }
                }
                mapButton("Весь маршрут", symbol: "arrow.up.left.and.arrow.down.right", action: showAll)
            }
        }
    }

    @ViewBuilder private var clientButton: some View {
        if isDriving, dispatcher.isDemo, let order = day?.clientToWatch {
            Button { watched = order } label: { Label("Глазами клиента", systemImage: "eye.fill") }
                .font(Typography.captionStrong)
                .foregroundStyle(Theme.onPickup)
                .padding(.horizontal, Metrics.spacingM)
                .frame(minHeight: Metrics.mapButton)
                .background(Theme.pickup, in: .rect(cornerRadius: 18))
                .shadow(color: .black.opacity(0.16), radius: 8, y: 4)
                .fixedSize()
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
    }

    private func mapButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Theme.textPrimary)
            .frame(width: Metrics.mapButton, height: Metrics.mapButton)
            .background(Theme.surface, in: .rect(cornerRadius: 18))
            .shadow(color: .black.opacity(0.16), radius: 8, y: 4)
    }

    private var panel: some View {
        VStack(spacing: Metrics.spacingM) {
            if let day, isDriving {
                StopPanel(day: day, metresLeft: metresLeft, isExpanded: $isExpanded, hint: hint, look: look, arrive: dispatcher.arrive, count: { sheet = .count })
            } else if let day, hasDraft {
                DraftPanel(day: day, isExpanded: $isExpanded, hint: hint, look: look) { sheet = .start }
            } else {
                IdlePanel(next: next, toReceive: toReceive.first, readyCount: ready.count, hint: hint, build: build) {
                    navigation.perform($0, orders: orders, shipments: shipments)
                }
            }
        }
        .padding(.horizontal, Metrics.spacingL)
        .padding(.vertical, Metrics.spacingL)
        .readableWidth()
        .background(alignment: .top) {
            UnevenRoundedRectangle(topLeadingRadius: Metrics.radiusPanel, topTrailingRadius: Metrics.radiusPanel)
                .fill(Theme.surface)
                .shadow(color: .black.opacity(0.12), radius: 14, y: -4)
                .ignoresSafeArea(edges: .bottom)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { panelHeight = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { tabBarHeight = $0 }
        .animation(Motion.screen, value: isExpanded)
    }

    @ViewBuilder private func content(_ sheet: Sheet) -> some View {
        switch sheet {
        case .start:
            StartDaySheet { float in
                dispatcher.start(float: float)
                moveOn()
            }
        case .count: NavigationStack { DayTotalScreen(isClosing: true) }
        case .receive(let shipment):
            NavigationStack {
                ShipmentScreen(shipment: shipment)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { self.sheet = nil } } }
            }
        case .order(let order): NavigationStack { OrderScreen(order: order).toolbar { CloseButton() } }
        }
    }
}

private struct RouteProgressBar: View {
    let day: WorkDay
    @Environment(Dispatcher.self) private var dispatcher

    var body: some View {
        let route = day.route
        let index = route.firstIndex { $0 === day.nextStop } ?? 0
        HStack(spacing: Metrics.spacingM) {
            HStack(spacing: 3) {
                ForEach(route) { stop in
                    Capsule().fill(color(stop)).frame(height: 8)
                }
            }
            .accessibilityHidden(true)
            Label("\(day.boxesInVan)", systemImage: "shippingbox")
                .font(Typography.badge)
                .foregroundStyle(Theme.pickupText)
                .accessibilityLabel("В машине \(Format.boxes(day.boxesInVan))")
            Text("Точка \(index + 1) из \(route.count)")
                .font(Typography.badge)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .fixedSize()
            if dispatcher.canUndo {
                Button("Отменить") { Task { await dispatcher.undoLast() } }
                    .font(Typography.badge)
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, Metrics.spacingM)
                    .frame(minHeight: Metrics.minTapTarget)
                    .background(Theme.surfaceSecondary, in: .rect(cornerRadius: 15))
                    .fixedSize()
                    .accessibilityLabel("Отменить последнюю отметку")
            }
        }
        .padding(.leading, Metrics.spacingL)
        .padding(.trailing, Metrics.spacingS)
        .frame(minHeight: 60)
        .background(Theme.surface, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private func color(_ stop: RouteStop) -> Color {
        if stop.finishedAt != nil { return stop.order?.delivery == .refused ? Theme.danger : Theme.money }
        return stop === day.nextStop ? stop.kind.color : Theme.separator
    }
}
