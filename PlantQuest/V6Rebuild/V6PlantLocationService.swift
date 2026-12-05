import CoreLocation
import Combine
import Foundation

@MainActor
final class V6PlantLocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var locating = false
    @Published private(set) var message: String?
    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var completion: CheckedContinuation<V6PlantLocationFix?, Never>?
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    func locate() async -> V6PlantLocationFix? {
        guard !locating else { return nil }
        locating = true; message = nil
        return await withCheckedContinuation { continuation in
            completion = continuation
            timeout = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(20)); try Task.checkCancellation() }
                catch { return }
                self?.finish(nil, message: "暂时无法定位，可以手动填写位置线索。")
            }
            switch manager.authorizationStatus {
            case .notDetermined: manager.requestWhenInUseAuthorization()
            case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
            default: finish(nil, message: "未允许定位，可以手动填写位置线索。")
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard locating else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        case .denied, .restricted: finish(nil, message: "未允许定位，可以手动填写位置线索。")
        default: break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard locating, let location = locations.last(where: { $0.horizontalAccuracy >= 0 && abs($0.timestamp.timeIntervalSinceNow) < 120 }) else { return }
        manager.stopUpdatingLocation()
        geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "zh_CN")) { [weak self] marks, _ in
            Task { @MainActor [weak self] in
                let mark = marks?.first
                let parts = [mark?.locality, mark?.subLocality, mark?.name].compactMap { $0 }
                var seen = Set<String>()
                let address = parts.filter { seen.insert($0).inserted }.joined(separator: " · ")
                let fallback = String(format: "%.5f, %.5f", location.coordinate.latitude, location.coordinate.longitude)
                self?.finish(.init(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                    accuracy: location.horizontalAccuracy, capturedAt: location.timestamp,
                    address: address.isEmpty ? fallback : address, city: mark?.locality), message: "已定位，可补充更具体的位置线索。")
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(nil, message: "暂时无法定位，可以手动填写位置线索。")
    }

    func cancel() { finish(nil, message: nil) }

    private func finish(_ value: V6PlantLocationFix?, message: String?) {
        guard let completion else { return }
        self.completion = nil
        timeout?.cancel(); timeout = nil
        manager.stopUpdatingLocation(); geocoder.cancelGeocode()
        locating = false; self.message = message
        completion.resume(returning: value)
    }
}
