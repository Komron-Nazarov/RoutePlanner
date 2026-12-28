//
//  CityMapView.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 27/12/26.
//

@preconcurrency import MapLibre
import RasonCore
import SwiftUI

struct CityMapView: UIViewRepresentable {
    let scene: CityScene
    var camera: CameraCommand?
    var toss: Dispatcher.Toss?
    /// What the bars and the panel cover.
    var covered = UIEdgeInsets.zero
    var onPin: (UUID) -> Void = { _ in }
    var onDepot: () -> Void = {}
    var onCenter: (Coordinate) -> Void = { _ in }
    var onDrive: (Double) -> Void = { _ in }
    var onArrive: () -> Void = {}
    var onUserMove: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> CityMapController { CityMapController() }

    func makeUIView(context: Context) -> MLNMapView {
        context.coordinator.makeMap()
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        context.coordinator.update(self, isDark: colorScheme == .dark, reduceMotion: reduceMotion)
    }

    static func dismantleUIView(_ map: MLNMapView, coordinator: CityMapController) {
        coordinator.stop()
    }
}

/// The style can be ready before the map has a size. Then the first camera move has to wait for the size.
private final class SizedMapView: MLNMapView {
    var onResize: () -> Void = {}
    private var size = CGSize.zero

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != size else { return }
        size = bounds.size
        onResize()
    }
}

/// Owns the map: puts the scene into the style sources and moves the van and the camera.
@MainActor
final class CityMapController: NSObject {
    private static let cityBounds = MLNCoordinateBounds(
        sw: CLLocationCoordinate2D(latitude: 38.47, longitude: 68.68),
        ne: CLLocationCoordinate2D(latitude: 38.66, longitude: 68.90)
    )

    private var map: MLNMapView!
    private var view: CityMapView?
    private var isDark: Bool?
    private var reduceMotion = false
    private var isStyleReady = false

    private var shownScene: CityScene?
    private var shownCamera: UUID?
    private var pendingCamera: CameraMove?
    /// Stays until the person moves the map, so a new panel height does not push the route off the screen.
    private var lastMove: CameraMove?
    private var shownToss: UUID?
    private var shownInsets: UIEdgeInsets?
    private var needsHighlight = false
    private var vanDrives: Bool?

    private var link: CADisplayLink?
    private var drive: Drive?
    private var flight: Flight?
    private var vanPoint: Coordinate?
    private var vanHeading = 0.0
    private var isFollowing = false

    private struct Drive {
        let legID: UUID
        let path: RoadPath
        let clock: DriveClock
        let isGlide: Bool
        var trimmed: CFTimeInterval = 0
        var reported: CFTimeInterval = 0
        var cameraHeading: Double
    }

    private struct Flight {
        let toss: Dispatcher.Toss
        let from, to: Coordinate
        let begin: CFTimeInterval
        static let seconds = 0.52
        var gap: Double { min(0.11, 0.5 / Double(max(toss.count, 1))) }
    }

    func makeMap() -> MLNMapView {
        let map = SizedMapView(frame: .zero)
        map.onResize = { [weak self] in if self?.isStyleReady == true { self?.show() } }
        self.map = map
        map.delegate = self
        map.logoView.isHidden = true
        map.attributionButton.isHidden = true
        map.compassView.isHidden = true
        map.automaticallyAdjustsContentInset = false
        map.minimumZoomLevel = 10.5
        map.maximumZoomLevel = 18.5
        map.maximumScreenBounds = Self.cityBounds
        map.setCenter(DemoData.shop.location, zoomLevel: 13.5, animated: false)
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        for recognizer in map.gestureRecognizers ?? [] {
            if let other = recognizer as? UITapGestureRecognizer, other.numberOfTapsRequired == 2 { tap.require(toFail: other) }
        }
        map.addGestureRecognizer(tap)
        return map
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func update(_ view: CityMapView, isDark: Bool, reduceMotion: Bool) {
        self.view = view
        self.reduceMotion = reduceMotion
        if self.isDark != isDark {
            self.isDark = isDark
            isStyleReady = false
            map.styleURL = try? MapStyle.url(isDark ? .dark : .light, isDark: isDark)
        }
        if shownInsets != view.covered {
            shownInsets = view.covered
            map.setContentInset(view.covered, animated: false, completionHandler: nil)
            if pendingCamera == nil { pendingCamera = lastMove }
        }
        if let camera = view.camera, camera.id != shownCamera {
            shownCamera = camera.id
            pendingCamera = camera.move
        }
        if isStyleReady { show() }
    }

    private func show() {
        guard let view else { return }
        let scene = view.scene
        if scene != shownScene {
            shownScene = scene
            if map.showsUserLocation != scene.showsLocation { map.showsUserLocation = scene.showsLocation }
            drawPins(scene)
            if scene.van?.legID != drive?.legID || scene.van?.drives != vanDrives { prepareVan(scene) }
            drawRoute(scene)
            drawModels()
        }
        if let toss = view.toss, toss.id != shownToss {
            shownToss = toss.id
            startFlight(toss)
        }
        if let move = pendingCamera, map.bounds.width > 0 {
            pendingCamera = nil
            perform(move)
        }
    }

    // MARK: Drawing

    private func source(_ name: MapStyle.Source) -> MLNShapeSource? {
        map.style?.source(withIdentifier: name.rawValue) as? MLNShapeSource
    }

    private func drawPins(_ scene: CityScene) {
        guard let style = map.style else { return }
        let features = scene.pins.map { pin in
            let name = PinImage.name(pin)
            if style.image(forName: name) == nil {
                style.setImage(PinImage.make(pin, isDark: isDark == true), forName: name)
            }
            let feature = MLNPointFeature()
            feature.coordinate = pin.point.location
            feature.attributes = ["id": pin.id.uuidString, "image": name, "order": pin.state == .next ? 2 : pin.state == .open ? 1 : 0]
            return feature
        }
        source(.pins)?.shape = MLNShapeCollectionFeature(shapes: features)
    }

    private func drawRoute(_ scene: CityScene, passed: Double? = nil) {
        var paths = scene.route.map(\.points)
        if let passed, let first = scene.route.first { paths[0] = first.split(at: passed).ahead }
        let lines = paths.filter { $0.count > 1 }.map { points in
            var coordinates = points.map(\.location)
            return MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))
        }
        let shape = MLNShapeCollectionFeature(shapes: lines)
        source(.route)?.shape = shape
        if passed == nil { source(.routeRoom)?.shape = shape }
    }

    private func drawModels() {
        drawVan()
        let palette: MapPalette = isDark == true ? .dark : .light
        let depots = shownScene?.depots.flatMap { MapBlocks.depot($0, palette: palette, zoom: map.zoomLevel) } ?? []
        source(.depot)?.shape = MLNShapeCollectionFeature(shapes: depots)
    }

    private func drawVan() {
        var van: [MLNPolygonFeature] = []
        if let scene = shownScene?.van, let vanPoint {
            let loading = flight.map { $0.toss.isLoading ? $0.toss.count : 0 } ?? 0
            van = MapBlocks.van(at: vanPoint, heading: vanHeading, boxes: scene.boxes - loading, zoom: map.zoomLevel)
        }
        source(.van)?.shape = MLNShapeCollectionFeature(shapes: van)
    }

    /// Paints the house of the next stop. Tiles have no ids, so the closest building on screen is taken.
    private func highlightTarget() {
        guard let target = shownScene?.target, target.kind != .pickup, map.zoomLevel > 14 else {
            source(.highlight)?.shape = nil
            return
        }
        let center = map.convert(target.point.location, toPointTo: map)
        let area = CGRect(x: center.x - 60, y: center.y - 60, width: 120, height: 120)
        let homes = map.visibleFeatures(in: area, styleLayerIdentifiers: [MapStyle.buildings])
        func corners(_ home: MLNPolygonFeature) -> [Coordinate] {
            UnsafeBufferPointer(start: home.coordinates, count: Int(home.pointCount)).map(Coordinate.init)
        }
        func distance(_ home: MLNPolygonFeature) -> Double {
            MapBlocks.contains(corners(home), target.point) ? 0 : Coordinate(home.coordinate).distance(to: target.point)
        }
        let closest = homes.compactMap { $0 as? MLNPolygonFeature }.min { distance($0) < distance($1) }
        guard let closest, distance(closest) < 80 else { return }
        var points = MapBlocks.grown(corners(closest), by: 0.5).map(\.location)
        let feature = MLNPolygonFeature(coordinates: &points, count: UInt(points.count))
        let height = (closest.attribute(forKey: "h") as? NSNumber)?.doubleValue ?? 6
        feature.attributes = [
            "color": target.kind == .dropOff ? "#1E9355" : MapPalette.van, "base": 0, "height": height + 0.5
        ]
        source(.highlight)?.shape = feature
    }

    // MARK: Van

    private func prepareVan(_ scene: CityScene) {
        vanDrives = scene.van?.drives
        guard let van = scene.van, let start = van.path.points.first else {
            drive = nil
            vanPoint = nil
            return
        }
        if let seconds = van.glide, let vanPoint { return glide(van, from: vanPoint, seconds: seconds) }
        vanPoint = start
        if let next = van.path.point(at: min(25, van.path.length / 2)), van.path.length > 1 { vanHeading = start.heading(to: next) }
        guard van.drives else {
            drive = nil
            return
        }
        guard !reduceMotion, van.path.length > 5 else {
            vanPoint = van.path.points.last
            drive = nil
            Task { view?.onArrive() }
            return
        }
        let wait = view?.toss?.isLoading == true && view?.toss?.id != shownToss ? 2.2 : 1.1
        drive = Drive(
            legID: van.legID, path: van.path, clock: DriveClock(length: van.path.length, begin: CACurrentMediaTime() + wait),
            isGlide: false, cameraHeading: vanHeading
        )
        run()
    }

    private func glide(_ van: CityScene.Van, from point: Coordinate, seconds: Double) {
        let path = RoadPath([point] + (van.path.points.count > 1 ? Array(van.path.points.dropFirst()) : van.path.points))
        guard !reduceMotion, seconds > 0, path.length > 1, path.length < 3_000 else {
            drive = nil
            vanPoint = path.points.last
            return
        }
        drive = Drive(
            legID: van.legID, path: path, clock: DriveClock(length: path.length, begin: CACurrentMediaTime(), seconds: seconds),
            isGlide: true, cameraHeading: vanHeading
        )
        run()
    }

    private func run() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick() {
        let now = CACurrentMediaTime()
        if var current = drive { move(&current, now) }
        if let flight { draw(flight, now) }
        if drive == nil, flight == nil { stop() }
    }

    private func move(_ current: inout Drive, _ now: CFTimeInterval) {
        let part = current.clock.part(at: now)
        guard part > 0 else { return }
        let passed = current.clock.distance(at: now)
        if let point = current.path.point(at: passed) {
            vanPoint = point
            if let ahead = current.path.point(at: min(current.path.length, passed + 14)), ahead.distance(to: point) > 1 {
                vanHeading = turn(vanHeading, to: point.heading(to: ahead), by: 0.22)
            }
        }
        current.cameraHeading = turn(current.cameraHeading, to: vanHeading, by: 0.06)
        drawVan()
        if isFollowing { map.setCamera(followCamera(heading: current.cameraHeading), animated: false) }
        if !current.isGlide, now - current.trimmed > 0.03, let scene = shownScene {
            current.trimmed = now
            drawRoute(scene, passed: passed)
        }
        if now - current.reported > 0.1 {
            current.reported = now
            view?.onDrive(current.path.length - passed)
        }
        if part >= 1 {
            drive = nil
            view?.onArrive()
        } else {
            drive = current
        }
    }

    private var isMoving: Bool { drive.map { CACurrentMediaTime() > $0.clock.begin } ?? false }

    private func turn(_ from: Double, to: Double, by part: Double) -> Double {
        let difference = (to - from + 540).truncatingRemainder(dividingBy: 360) - 180
        return from + difference * part
    }

    // MARK: Flying boxes

    private func startFlight(_ toss: Dispatcher.Toss) {
        guard !reduceMotion, toss.count > 0, let van = vanPoint else { return }
        flight = Flight(
            toss: toss, from: toss.isLoading ? toss.point : van, to: toss.isLoading ? van : toss.point,
            begin: CACurrentMediaTime()
        )
        drawModels()
        run()
    }

    private func draw(_ flight: Flight, _ now: CFTimeInterval) {
        var shapes: [MLNPolygonFeature] = [], isOver = true
        for index in 0..<min(flight.toss.count, 18) {
            let part = (now - flight.begin - Double(index) * flight.gap) / Flight.seconds
            if part < 1 { isOver = false }
            if (0..<1).contains(part) { shapes += MapBlocks.flying(from: flight.from, to: flight.to, part: part) }
        }
        source(.boxes)?.shape = MLNShapeCollectionFeature(shapes: shapes)
        if isOver {
            self.flight = nil
            drawModels()
        }
    }

    // MARK: Camera

    private func perform(_ move: CameraMove) {
        lastMove = move
        isFollowing = move == .follow
        let isFlat = shownScene?.isFlat == true
        switch move {
        case .overview(let points): showAll(points, isFlat: isFlat)
        case .follow: if drive == nil || !isMoving { animate(followCamera(heading: vanHeading)) }
        case .stop(let point): animate(camera(point, zoom: 16.8, pitch: isFlat ? 0 : 55, heading: isFlat ? 0 : vanHeading + 28))
        case .look(let point): animate(camera(point, zoom: 16.7, pitch: isFlat ? 0 : 55, heading: map.direction))
        case .pick(let point): animate(camera(point, zoom: 16, pitch: isFlat ? 0 : 35, heading: 0))
        }
    }

    private func followCamera(heading: Double) -> MLNMapCamera {
        let isFlat = shownScene?.isFlat == true
        return camera(vanPoint ?? DemoData.shop, zoom: 16.8, pitch: isFlat ? 0 : 58, heading: isFlat ? 0 : heading)
    }

    private func camera(_ point: Coordinate, zoom: Double, pitch: CGFloat, heading: Double) -> MLNMapCamera {
        let altitude = MLNAltitudeForZoomLevel(zoom, pitch, point.latitude, map.bounds.size)
        return MLNMapCamera(lookingAtCenter: point.location, altitude: altitude, pitch: pitch, heading: heading)
    }

    private func animate(_ camera: MLNMapCamera) {
        if reduceMotion {
            map.setCamera(camera, animated: false)
        } else {
            map.setCamera(camera, withDuration: Motion.camera, animationTimingFunction: CAMediaTimingFunction(name: .easeInEaseOut))
        }
    }

    private func showAll(_ points: [Coordinate], isFlat: Bool) {
        guard let first = points.first else { return }
        var bounds = MLNCoordinateBounds(sw: first.location, ne: first.location)
        for point in points {
            bounds.sw.latitude = min(bounds.sw.latitude, point.latitude)
            bounds.sw.longitude = min(bounds.sw.longitude, point.longitude)
            bounds.ne.latitude = max(bounds.ne.latitude, point.latitude)
            bounds.ne.longitude = max(bounds.ne.longitude, point.longitude)
        }
        guard Coordinate(bounds.sw).distance(to: Coordinate(bounds.ne)) > 200 else {
            return animate(camera(first, zoom: 15.5, pitch: isFlat ? 0 : 40, heading: 0))
        }
        let base = MLNMapCamera(lookingAtCenter: first.location, altitude: 5_000, pitch: isFlat ? 0 : 32, heading: isFlat ? 0 : -14)
        animate(tuned(map.camera(base, fitting: bounds, edgePadding: .zero), to: points))
    }

    /// The map fits a flat rectangle. With a tilt the near points slide off the screen, so real screen positions are used.
    private func tuned(_ camera: MLNMapCamera, to points: [Coordinate]) -> MLNMapCamera {
        let current = map.camera
        let area = map.bounds.inset(by: map.contentInset).inset(by: UIEdgeInsets(top: 56, left: 40, bottom: 24, right: 88))
        guard area.width > 0, area.height > 0 else { return camera }
        for _ in 0..<5 {
            map.setCamera(camera, animated: false)
            let places = points.map { map.convert($0.location, toPointTo: map) }
            let xs = places.map(\.x), ys = places.map(\.y)
            guard let left = xs.min(), let right = xs.max(), let upper = ys.min(), let bottom = ys.max() else { break }
            let middle = map.convert(camera.centerCoordinate, toPointTo: map)
            let scale = max((right - left) / area.width, (bottom - upper) / area.height)
            let center = CGPoint(
                x: (left + right) / 2 + (middle.x - area.midX) * scale,
                y: (upper + bottom) / 2 + (middle.y - area.midY) * scale
            )
            camera.centerCoordinate = map.convert(center, toCoordinateFrom: map)
            camera.altitude *= scale
        }
        map.setCamera(current, animated: false)
        return camera
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: map)
        let area = CGRect(x: point.x - 16, y: point.y - 16, width: 32, height: 32)
        if let pin = map.visibleFeatures(in: area, styleLayerIdentifiers: [MapStyle.pins]).first,
           let id = (pin.attribute(forKey: "id") as? String).flatMap(UUID.init) {
            view?.onPin(id)
        } else if !map.visibleFeatures(at: point, styleLayerIdentifiers: [MapStyle.depot]).isEmpty {
            view?.onDepot()
        }
    }
}

extension CityMapController: @preconcurrency MLNMapViewDelegate {
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        MapStyle.addLiveSources(to: style)
        style.setImage(PinImage.clear, forName: MapStyle.Source.routeRoom.rawValue)
        isStyleReady = true
        needsHighlight = true
        shownScene = nil
        show()
    }

    /// After a theme change the camera stands still, so the house is found once the new tiles are drawn.
    func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {
        guard needsHighlight, fullyRendered, drive == nil else { return }
        needsHighlight = false
        highlightTarget()
    }

    func mapViewRegionIsChanging(_ mapView: MLNMapView) {
        if drive == nil { drawModels() }
        view?.onCenter(Coordinate(mapView.centerCoordinate))
    }

    func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        guard drive == nil else { return }
        drawModels()
        highlightTarget()
        view?.onCenter(Coordinate(mapView.centerCoordinate))
    }

    func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {
        let gestures: MLNCameraChangeReason = [.gesturePan, .gesturePinch, .gestureRotate, .gestureTilt, .gestureZoomIn, .gestureZoomOut]
        guard !reason.isDisjoint(with: gestures) else { return }
        lastMove = nil
        isFollowing = false
        view?.onUserMove()
    }
}
