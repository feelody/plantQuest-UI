import Combine
import CoreLocation
import MapKit
import SwiftUI
import UIKit

enum LocationAccessStatus: Equatable {
    case authorized
    case notDetermined
    case denied
    case restricted
}

enum LocationEntryDecision: Equatable {
    case locate
    case explainBeforeRequest
    case offerFallback
}

enum LocationEntryPolicy {
    static func decision(for status: LocationAccessStatus) -> LocationEntryDecision {
        switch status {
        case .authorized:
            .locate
        case .notDetermined:
            .explainBeforeRequest
        case .denied, .restricted:
            .offerFallback
        }
    }
}

enum CampusLocationIssue: Equatable {
    case temporarilyUnavailable

    var message: String {
        "暂时无法取得当前位置。所有校园任务点仍可选择，也可以直接使用预置现场。"
    }
}

enum CampusDistanceFormatter {
    static func text(meters: Double) -> String? {
        guard meters.isFinite, meters >= 0, meters <= 50_000 else {
            return nil
        }
        if meters < 1_000 {
            return "距离约 \(Int(meters.rounded())) 米"
        }
        return String(format: "距离约 %.1f 公里", meters / 1_000)
    }
}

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
    @Published private(set) var issue: CampusLocationIssue?
    @Published private(set) var isLocating = false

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

    var accessStatus: LocationAccessStatus {
        switch authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            .authorized
        case .notDetermined:
            .notDetermined
        case .denied:
            .denied
        case .restricted:
            .restricted
        @unknown default:
            .restricted
        }
    }

    func requestAccess() {
        switch authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            requestCurrentLocation()
        case .denied, .restricted:
            break
        @unknown default:
            break
        }
    }

    func requestCurrentLocation() {
        guard isAuthorized else { return }
        issue = nil
        isLocating = true
        manager.requestLocation()
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        if isAuthorized {
            requestCurrentLocation()
        }
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateLocations locations: [CLLocation]
    ) {
        location = locations.last
        issue = nil
        isLocating = false
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLocating = false
        guard (error as? CLError)?.code != .denied else { return }
        issue = .temporarilyUnavailable
    }

    func clearIssue() {
        issue = nil
    }
}

struct CampusQuestMap: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
    @State private var locationAccessIssue: LocationAccessStatus?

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
        mapSurface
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
            .alert(
                "定位权限未开启",
                isPresented: Binding(
                    get: { locationAccessIssue != nil },
                    set: { if !$0 { locationAccessIssue = nil } }
                )
            ) {
                if locationAccessIssue == .denied {
                    Button("前往系统设置") {
                        locationAccessIssue = nil
                        openAppSettings()
                    }
                }
                Button("继续使用预置地图", role: .cancel) {
                    locationAccessIssue = nil
                }
            } message: {
                Text(locationAccessMessage)
            }
            .alert(
                "暂时无法定位",
                isPresented: Binding(
                    get: { locationService.issue != nil },
                    set: {
                        if !$0 {
                            locationService.clearIssue()
                        }
                    }
                )
            ) {
                Button("继续使用预置地图", role: .cancel) {
                    locationService.clearIssue()
                }
            } message: {
                Text(locationService.issue?.message ?? "")
            }
            .onReceive(locationService.$location.compactMap { $0 }) { location in
                centerMap(on: location.coordinate)
            }
            .onChange(of: locationService.authorizationStatus) {
                handleAuthorizationChange()
            }
    }

    private var mapSurface: some View {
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
                        Group {
                            if locationService.isLocating {
                                ProgressView()
                                    .tint(PQColor.forest)
                            } else {
                                Image(
                                    systemName: locationService.isAuthorized
                                        ? "location.fill"
                                        : "location"
                                )
                            }
                        }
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
                    .disabled(locationService.isLocating)
                    .accessibilityLabel("显示我的位置")
                }

                localPointSelector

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
    }

    private var selectedPoint: CampusQuestPoint {
        points.first(where: { $0.id == selectedPointID }) ?? points[0]
    }

    private var localPointSelector: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(points) { point in
                    let isSelected = selectedPointID == point.id
                    let pointStatus = status(for: point)

                    Button {
                        select(point)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: markerSymbol(for: point))
                            Text(point.name.replacingOccurrences(of: "调查点", with: ""))
                                .lineLimit(1)
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : PQColor.ink)
                        .padding(.horizontal, 11)
                        .frame(minHeight: 44)
                        .background(
                            isSelected ? pointStatus.color : PQColor.parchment,
                            in: Capsule()
                        )
                        .overlay {
                            if !isSelected {
                                Capsule()
                                    .stroke(pointStatus.color.opacity(0.38), lineWidth: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(point.name)，\(pointStatus.label)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel("本机预置校园任务点")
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
        guard
            let distanceText = CampusDistanceFormatter.text(
                meters: location.distance(from: destination)
            )
        else {
            return "预置校园点 · \(detail)"
        }
        return "\(distanceText) · \(detail)"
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
        switch LocationEntryPolicy.decision(for: locationService.accessStatus) {
        case .locate:
            locationService.requestCurrentLocation()
        case .explainBeforeRequest:
            showLocationExplanation = true
        case .offerFallback:
            locationAccessIssue = locationService.accessStatus
        }
    }

    private func handleAuthorizationChange() {
        let status = locationService.accessStatus
        if status == .denied || status == .restricted {
            locationAccessIssue = status
        }
    }

    private var locationAccessMessage: String {
        switch locationAccessIssue {
        case .denied:
            "位置权限已关闭。你可以前往系统设置开启，或继续选择本机预置的全部调查点。"
        case .restricted:
            "此设备限制了位置访问。全部调查点和预置现场仍可离线使用。"
        case .authorized, .notDetermined, .none:
            "你仍可选择所有调查点，并使用预置现场完成案件。"
        }
    }

    private func select(_ point: CampusQuestPoint) {
        selectedPointID = point.id
        centerMap(on: point.coordinate)
        HapticFeedback.selection()
    }

    private func centerMap(on coordinate: CLLocationCoordinate2D) {
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.selection
            )
        ) {
            cameraPosition = .region(
                MKCoordinateRegion(
                    center: coordinate,
                    span: MKCoordinateSpan(
                        latitudeDelta: 0.0035,
                        longitudeDelta: 0.0035
                    )
                )
            )
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(url)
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
