// ============================================================================
// V2GPSCityLocator.swift — CoreLocation GPS fix -> OFFLINE nearest city.
// ZERO reverse-geocoding services: nearest city is a pure Haversine lookup in
// `V2OfflineCityCatalog`; the EXACT GPS lat/lon is kept for prayer & Qibla math.
// kCLLocationAccuracyKilometer fast fix: reuse a fresh cached location (<= 15
// minutes old) else startUpdatingLocation (5s timeout, stop on first valid fix).
// ============================================================================

import CoreLocation
import Foundation

// MARK: - Exact GPS Coordinate Persistence (paired with the nearest offline city)

public enum V2GPSFixStore {
    public enum Keys {
        public static let lat = "sadaqa.v2.gps.lat"
        public static let lng = "sadaqa.v2.gps.lng"
        public static let cityId = "sadaqa.v2.gps.city_id"
    }

    public static func save(lat: Double, lng: Double, cityId: String, defaults: UserDefaults) {
        defaults.set(lat, forKey: Keys.lat)
        defaults.set(lng, forKey: Keys.lng)
        defaults.set(cityId, forKey: Keys.cityId)
    }

    public static func clear(defaults: UserDefaults) {
        [Keys.lat, Keys.lng, Keys.cityId].forEach { defaults.removeObject(forKey: $0) }
    }

    /// Selected offline city; carries the exact GPS coordinate only while it still matches the selection.
    public static func storedCity(defaults: UserDefaults) -> V2OfflineCity? {
        guard let base = defaults.string(forKey: V2OnboardingStore.Keys.cityId).flatMap(V2OfflineCityCatalog.city(byId:)) else { return nil }
        guard defaults.string(forKey: Keys.cityId) == base.id,
              let lat = defaults.object(forKey: Keys.lat) as? Double,
              let lng = defaults.object(forKey: Keys.lng) as? Double,
              abs(lat) <= 90, abs(lng) <= 180 else { return base }
        return base.withExactCoordinate(lat: lat, lng: lng)
    }
}

extension V2OfflineCity {
    /// Same city identity / timezone / method, but with the exact GPS coordinate for prayer & Qibla math.
    public func withExactCoordinate(lat: Double, lng: Double) -> V2OfflineCity {
        V2OfflineCity(
            id: id, nameAr: nameAr, nameEn: nameEn, countryEn: countryEn, lat: lat, lng: lng,
            timezoneId: timezoneId, defaultMethod: defaultMethod, defaultMadhab: defaultMadhab
        )
    }
}

// MARK: - GPS Locator

@MainActor
public final class V2GPSCityLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    // `nonisolated` computed: referenced from nonisolated default arguments / `isFresh`.
    nonisolated public static var freshFixMaxAgeSeconds: TimeInterval { 15 * 60 }
    nonisolated public static var fixTimeoutSeconds: TimeInterval { 5 }

    @Published public private(set) var isLocating = false
    @Published public var statusNote: String?

    private let manager = CLLocationManager()
    private var onCoordinate: ((CLLocationCoordinate2D) -> Void)?
    private var timeoutTask: Task<Void, Never>?

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// A fix is valid when CoreLocation reports a non-negative horizontal accuracy.
    nonisolated public static func isValid(_ location: CLLocation) -> Bool { location.horizontalAccuracy >= 0 }

    nonisolated public static func isFresh(_ location: CLLocation, now: Date = Date(), maxAge: TimeInterval = freshFixMaxAgeSeconds) -> Bool {
        isValid(location) && abs(now.timeIntervalSince(location.timestamp)) <= maxAge
    }

    public func requestCurrentCity(onCoordinate: @escaping (CLLocationCoordinate2D) -> Void) {
        self.onCoordinate = onCoordinate
        isLocating = true
        statusNote = nil
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            beginFix()
        default:
            fail("Location off — pick any offline city below.")
        }
    }

    private func beginFix() {
        if let cached = manager.location, Self.isFresh(cached) {
            finish(with: cached.coordinate)
            return
        }
        manager.startUpdatingLocation()
        timeoutTask?.cancel()
        timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(V2GPSCityLocator.fixTimeoutSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.handleTimeout()
        }
    }

    private func handleTimeout() {
        guard isLocating else { return }
        if let last = manager.location, Self.isValid(last) { finish(with: last.coordinate) } else { fail("Could not read GPS — choose an offline city below.") }
    }

    private func finish(with coordinate: CLLocationCoordinate2D) {
        manager.stopUpdatingLocation()
        timeoutTask?.cancel()
        isLocating = false
        let callback = onCoordinate
        onCoordinate = nil
        callback?(coordinate)
    }

    private func fail(_ note: String) {
        manager.stopUpdatingLocation()
        timeoutTask?.cancel()
        isLocating = false
        statusNote = note
    }

    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.isLocating else { return }
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.beginFix()
            } else if status != .notDetermined {
                self.fail("Location unavailable — select an offline city.")
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last(where: { Self.isValid($0) })?.coordinate else { return }
        Task { @MainActor in
            guard self.isLocating else { return }
            self.finish(with: coordinate)
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        if (error as? CLError)?.code == .locationUnknown { return } // transient; the 5s timeout resolves it
        Task { @MainActor in
            guard self.isLocating else { return }
            self.fail("Could not read GPS — choose an offline city below.")
        }
    }
}
