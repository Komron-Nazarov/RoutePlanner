//
//  CourierLocator.swift
//  RoutePlanner
//
//  Created by Komron Nazarov on 28/12/26.
//

import CoreLocation
import RasonCore

/// The phone travels in the van, so its place is the place of the van. Works only during a route.
@MainActor
final class CourierLocator: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let onMove: (Coordinate) -> Void
    private let onDenied: (Bool) -> Void
    private var isRunning = false

    init(onMove: @escaping (Coordinate) -> Void, onDenied: @escaping (Bool) -> Void) {
        self.onMove = onMove
        self.onDenied = onDenied
        super.init()
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.delegate = self
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        apply(manager.authorizationStatus)
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
    }

    private func apply(_ status: CLAuthorizationStatus) {
        onDenied(status == .denied || status == .restricted)
        guard isRunning else { return }
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            // The phone is locked or shows the navigator most of the way.
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        apply(manager.authorizationStatus)
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard isRunning, let last = locations.last, last.horizontalAccuracy >= 0, last.horizontalAccuracy < 200 else { return }
        onMove(Coordinate(last.coordinate))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}
}
