import Combine
import CoreLocation
import MapKit
import SwiftUI

enum QuestPointStatus: String, Hashable {
    case available
    case completed
    case seasonal

    var label: String {
        switch self {
        case .available: "可调查"
        case .completed: "已完成"
        case .seasonal: "季节限定"
        }
    }

    var color: Color {
        switch self {
        case .available: PQColor.terracotta
        case .completed: PQColor.moss
        case .seasonal: Color(red: 0.55, green: 0.30, blue: 0.92)
        }
    }
}

struct CampusQuestPoint: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let latitude: Double
    let longitude: Double
    let status: QuestPointStatus

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static let demoPoints: [CampusQuestPoint] = [
        CampusQuestPoint(
            id: "gingko-walk",
            name: "银杏道调查点",
            subtitle: "当前案件：叶缘失踪案",
            latitude: 31.28216,
            longitude: 121.50655,
            status: .available
        ),
        CampusQuestPoint(
            id: "library-garden",
            name: "图书馆花园",
            subtitle: "已发现：香樟与桂花",
            latitude: 31.28305,
            longitude: 121.50558,
            status: .completed
        ),
        CampusQuestPoint(
            id: "biology-corner",
            name: "生物馆前",
            subtitle: "春季任务：提前到来的春天",
            latitude: 31.28141,
            longitude: 121.50745,
            status: .seasonal
        ),
        CampusQuestPoint(
            id: "north-grove",
            name: "北侧林地",
            subtitle: "待解锁：长得很像的陌生人",
            latitude: 31.28362,
            longitude: 121.50768,
            status: .seasonal
        )
    ]
}

final class CampusLocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var authorizationStatus: CLAuthorizationStatus
    @Published private(set) var location: CLLocation?

    private let manager = CLLocationManager()

    override init() {
        authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
    }

    var isAuthorized: Bool {
        authorizationStatus == .authorizedWhenInUse
            || authorizationStatus == .authorizedAlways
    }

    var isDenied: Bool {
        authorizationStatus == .denied || authorizationStatus == .restricted
    }

    func requestAccess() {
        switch authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            break
        @unknown default:
            break
        }
    }

    func requestCurrentLocation() {
        guard isAuthorized else { return }
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if isAuthorized {
            manager.requestLocation()
        }
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        location = locations.last
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // The map remains fully usable with the preconfigured campus points.
    }
}

struct CampusQuestMap: View {
    @StateObject private var locationService = CampusLocationService()
    @State private var selectedPointID: String? = CampusQuestPoint.demoPoints[0].id
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.2824, longitude: 121.5066),
            span: MKCoordinateSpan(latitudeDelta: 0.0042, longitudeDelta: 0.0042)
        )
    )
    @State private var showLocationExplanation = false
    @State private var showLocationDenied = false

    private let points = CampusQuestPoint.demoPoints

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $cameraPosition, selection: $selectedPointID) {
                ForEach(points) { point in
                    Marker(point.name, systemImage: markerSymbol(for: point), coordinate: point.coordinate)
                        .tint(point.status.color)
                        .tag(point.id)
                }

                if locationService.isAuthorized {
                    UserAnnotation()
                }
            }
            .mapStyle(
                .standard(
                    elevation: .flat,
                    pointsOfInterest: .excludingAll,
                    showsTraffic: false
                )
            )
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .accessibilityIdentifier("campusQuestMap")

            VStack {
                HStack {
                    Text("演示点位 · 待实地确认")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.ink)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(PQColor.sunlight, in: Capsule())

                    Spacer()

                    Button {
                        handleLocationButton()
                    } label: {
                        Image(
                            systemName: locationService.isAuthorized
                                ? "location.fill"
                                : "location"
                        )
                        .frame(width: 44, height: 44)
                        .background(.ultraThinMaterial, in: Circle())
                    }
                    .foregroundStyle(PQColor.forest)
                    .accessibilityLabel("显示我的位置")
                }

                Spacer()

                selectedPointCard
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
        }
        .confirmationDialog(
            "只在查看地图时使用位置",
            isPresented: $showLocationExplanation
        ) {
            Button("允许显示当前位置") {
                locationService.requestAccess()
            }
            Button("暂不使用", role: .cancel) {}
        } message: {
            Text("位置只用于估算你与调查点的距离。PlantQuest 不会持续追踪，也不会上传位置。")
        }
        .alert("定位权限未开启", isPresented: $showLocationDenied) {
            Button("继续使用预置地图", role: .cancel) {}
        } message: {
            Text("你仍可选择所有调查点，并使用预置现场完成案件。")
        }
        .onReceive(locationService.$location.compactMap { $0 }) { location in
            withAnimation {
                cameraPosition = .region(
                    MKCoordinateRegion(
                        center: location.coordinate,
                        span: MKCoordinateSpan(
                            latitudeDelta: 0.0035,
                            longitudeDelta: 0.0035
                        )
                    )
                )
            }
        }
    }

    private var selectedPoint: CampusQuestPoint {
        points.first(where: { $0.id == selectedPointID }) ?? points[0]
    }

    private var selectedPointCard: some View {
        HStack(spacing: PQSpacing.sm) {
            Image(systemName: markerSymbol(for: selectedPoint))
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(selectedPoint.status.color, in: RoundedRectangle(cornerRadius: 14))

            VStack(alignment: .leading, spacing: 3) {
                Text(selectedPoint.name)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(distanceAndStatusText(for: selectedPoint))
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
            }
            Spacer()
            Text(selectedPoint.status.label)
                .font(.caption2.bold())
                .foregroundStyle(selectedPoint.status.color)
        }
        .paperCard(padding: 12)
    }

    private func markerSymbol(for point: CampusQuestPoint) -> String {
        switch point.status {
        case .available: "magnifyingglass"
        case .completed: "checkmark"
        case .seasonal: "sparkles"
        }
    }

    private func distanceAndStatusText(for point: CampusQuestPoint) -> String {
        guard let location = locationService.location else {
            return point.subtitle
        }

        let destination = CLLocation(
            latitude: point.latitude,
            longitude: point.longitude
        )
        let distance = Int(location.distance(from: destination).rounded())
        return "距离约 \(distance) 米 · \(point.subtitle)"
    }

    private func handleLocationButton() {
        if locationService.isDenied {
            showLocationDenied = true
        } else if locationService.isAuthorized {
            locationService.requestCurrentLocation()
        } else {
            showLocationExplanation = true
        }
    }
}
