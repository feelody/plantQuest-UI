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
    let questID: String
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    static let demoPoints: [CampusQuestPoint] = [
        CampusQuestPoint(
            id: "gingko-walk",
            name: "银杏道调查点",
            questID: "case-leaf-edge",
            latitude: 31.28216,
            longitude: 121.50655
        ),
        CampusQuestPoint(
            id: "library-garden",
            name: "图书馆花园",
            questID: "case-lookalike-leaves",
            latitude: 31.28305,
            longitude: 121.50558
        ),
        CampusQuestPoint(
            id: "biology-corner",
            name: "生物馆前",
            questID: "case-early-spring",
            latitude: 31.28141,
            longitude: 121.50745
        ),
        CampusQuestPoint(
            id: "north-grove",
            name: "北侧林地",
            questID: "case-lookalike-leaves",
            latitude: 31.28362,
            longitude: 121.50768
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
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @StateObject private var locationService = CampusLocationService()
    @State private var selectedPointID: String?
    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 31.2824, longitude: 121.5066),
            span: MKCoordinateSpan(latitudeDelta: 0.0042, longitudeDelta: 0.0042)
        )
    )
    @State private var showLocationExplanation = false
    @State private var showLocationDenied = false

    private let points = CampusQuestPoint.demoPoints
    private let onOpenQuest: ((Quest) -> Void)?

    init(
        initialQuestID: String? = nil,
        onOpenQuest: ((Quest) -> Void)? = nil
    ) {
        self.onOpenQuest = onOpenQuest
        let initialPoint = CampusQuestPoint.demoPoints.first {
            $0.questID == initialQuestID
        } ?? CampusQuestPoint.demoPoints[0]
        _selectedPointID = State(initialValue: initialPoint.id)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Map(position: $cameraPosition, selection: $selectedPointID) {
                ForEach(points) { point in
                    Marker(point.name, systemImage: markerSymbol(for: point), coordinate: point.coordinate)
                        .tint(status(for: point).color)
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
                        .background {
                            if reduceTransparency {
                                Circle().fill(PQColor.fieldPaper)
                            } else {
                                Circle().fill(.ultraThinMaterial)
                            }
                        }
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
        let pointStatus = status(for: selectedPoint)

        return Button {
            guard
                let onOpenQuest,
                let quest = SampleContent.quest(id: selectedPoint.questID)
            else { return }
            onOpenQuest(quest)
        } label: {
            HStack(spacing: PQSpacing.sm) {
                Image(systemName: markerSymbol(for: selectedPoint))
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(pointStatus.color, in: RoundedRectangle(cornerRadius: 14))

                VStack(alignment: .leading, spacing: 3) {
                    Text(selectedPoint.name)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(distanceAndStatusText(for: selectedPoint))
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text(pointStatus.label)
                        .font(.caption2.bold())
                        .foregroundStyle(pointStatus.color)
                    if onOpenQuest != nil {
                        Image(systemName: "arrow.right.circle.fill")
                            .foregroundStyle(PQColor.forest)
                    }
                }
            }
            .paperCard(padding: 12)
        }
        .buttonStyle(.plain)
        .disabled(onOpenQuest == nil)
    }

    private func markerSymbol(for point: CampusQuestPoint) -> String {
        switch status(for: point) {
        case .available: "magnifyingglass"
        case .completed: "checkmark"
        case .seasonal: "sparkles"
        }
    }

    private func distanceAndStatusText(for point: CampusQuestPoint) -> String {
        let detail = pointDetail(for: point)
        guard let location = locationService.location else {
            return detail
        }

        let destination = CLLocation(
            latitude: point.latitude,
            longitude: point.longitude
        )
        let distance = Int(location.distance(from: destination).rounded())
        return "距离约 \(distance) 米 · \(detail)"
    }

    private func status(for point: CampusQuestPoint) -> QuestPointStatus {
        guard let quest = SampleContent.quest(id: point.questID) else {
            return .available
        }
        if appState.hasCompleted(quest.id) {
            return .completed
        }
        return quest.template == .seasonalRevisit ? .seasonal : .available
    }

    private func pointDetail(for point: CampusQuestPoint) -> String {
        guard let quest = SampleContent.quest(id: point.questID) else {
            return "自然观察点"
        }
        if appState.hasCompleted(quest.id) {
            return "已完成：\(quest.title)"
        }
        if appState.activeSession(for: quest.id) != nil {
            return "继续调查：\(quest.title)"
        }
        return "当前可调查：\(quest.title)"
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

struct CampusMapExplorerView: View {
    let onOpenQuest: (Quest) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        VStack(alignment: .leading, spacing: 5) {
                            SectionEyebrow(text: "CAMPUS FIELD MAP")
                            Text("校园探索地图")
                                .font(.system(.largeTitle, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                            Text("发现附近案件点。定位不是必需条件，所有案件均可使用预置现场。")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        CampusQuestMap(onOpenQuest: onOpenQuest)
                            .frame(minHeight: 520)

                        HStack(spacing: 12) {
                            MapLegendItem(status: .available)
                            MapLegendItem(status: .completed)
                            MapLegendItem(status: .seasonal)
                        }
                        .frame(maxWidth: .infinity)

                        Label(
                            "当前为演示点位，正式参赛点位将在校园实地踏勘后替换。",
                            systemImage: "mappin.and.ellipse"
                        )
                        .font(.footnote)
                        .foregroundStyle(PQColor.mutedInk)
                        .paperCard()
                    }
                    .frame(maxWidth: 760)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

private struct MapLegendItem: View {
    let status: QuestPointStatus

    var body: some View {
        Label(status.label, systemImage: "circle.fill")
            .font(.caption2.bold())
            .foregroundStyle(status.color)
            .frame(maxWidth: .infinity)
    }
}
