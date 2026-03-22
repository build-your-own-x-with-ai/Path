import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private let trackStore: TrackStore
    private let trackingPreferenceKey = "trackingEnabled"

    private(set) var authorizationStatus: CLAuthorizationStatus
    private(set) var accuracyAuthorization: CLAccuracyAuthorization
    private(set) var currentLocation: CLLocation?
    private(set) var lastErrorMessage: String?
    private(set) var isTrackingEnabled: Bool

    init(trackStore: TrackStore) {
        self.trackStore = trackStore
        self.authorizationStatus = manager.authorizationStatus
        self.accuracyAuthorization = manager.accuracyAuthorization
        self.currentLocation = nil
        self.isTrackingEnabled = UserDefaults.standard.bool(forKey: trackingPreferenceKey)

        super.init()

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = kCLDistanceFilterNone
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        configureBackgroundLocationSupport()
        currentLocation = manager.location

        restoreTrackingIfNeeded()
    }

    var isAuthorizedForTracking: Bool {
        authorizationStatus == .authorizedAlways || authorizationStatus == .authorizedWhenInUse
    }

    func requestAuthorization() {
        manager.requestAlwaysAuthorization()
    }

    func toggleTracking() {
        isTrackingEnabled ? stopTracking() : startTracking()
    }

    func startTracking() {
        isTrackingEnabled = true
        UserDefaults.standard.set(true, forKey: trackingPreferenceKey)

        switch authorizationStatus {
        case .notDetermined:
            requestAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            startServices()
        case .restricted, .denied:
            lastErrorMessage = "请在系统设置中允许“始终”或“使用 App 期间”访问位置。"
        @unknown default:
            lastErrorMessage = "定位权限状态未知。"
        }
    }

    func stopTracking() {
        isTrackingEnabled = false
        UserDefaults.standard.set(false, forKey: trackingPreferenceKey)
        manager.stopUpdatingLocation()

        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            manager.stopMonitoringSignificantLocationChanges()
        }
    }

    func refreshAuthorization() {
        authorizationStatus = manager.authorizationStatus
        accuracyAuthorization = manager.accuracyAuthorization
        currentLocation = manager.location
        restoreTrackingIfNeeded()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        accuracyAuthorization = manager.accuracyAuthorization
        restoreTrackingIfNeeded()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latestLocation = locations.last(where: \.isRecordableLocation) ?? locations.last else {
            return
        }

        currentLocation = latestLocation

        guard isTrackingEnabled else {
            return
        }

        for location in locations where location.isRecordableLocation {
            trackStore.append(location)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let nsError = error as NSError
        guard nsError.domain != kCLErrorDomain || nsError.code != CLError.locationUnknown.rawValue else {
            return
        }

        lastErrorMessage = error.localizedDescription
    }

    private func restoreTrackingIfNeeded() {
        guard isTrackingEnabled, isAuthorizedForTracking else {
            return
        }

        startServices()
    }

    private func startServices() {
        manager.startUpdatingLocation()

        if CLLocationManager.significantLocationChangeMonitoringAvailable() {
            manager.startMonitoringSignificantLocationChanges()
        }
    }

    private func configureBackgroundLocationSupport() {
        guard isBackgroundLocationDeclared else {
            manager.allowsBackgroundLocationUpdates = false
            manager.showsBackgroundLocationIndicator = false
            return
        }

        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
    }

    private var isBackgroundLocationDeclared: Bool {
        guard let backgroundModes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] else {
            return false
        }

        return backgroundModes.contains("location")
    }
}

private extension CLLocation {
    var isRecordableLocation: Bool {
        guard horizontalAccuracy > 0, horizontalAccuracy <= 65 else {
            return false
        }

        guard abs(timestamp.timeIntervalSinceNow) <= 15 else {
            return false
        }

        return CLLocationCoordinate2DIsValid(coordinate)
    }
}
