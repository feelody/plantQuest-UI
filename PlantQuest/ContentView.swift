import SwiftUI

struct ContentView: View {
    private enum RootRoute: Hashable {
        case quickStart
        case signIn
        case app
    }

    @StateObject private var appState: AppState
    @StateObject private var profileStore = InvestigatorProfileStore()
    @StateObject private var classroomStore = ClassroomStore()
    @AppStorage("hasCompletedQuickStart") private var hasCompletedQuickStart = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasDismissedForcedQuickStart = false

    init() {
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-fresh-progress") {
            _appState = StateObject(
                wrappedValue: AppState(
                    persistence: UITestProgressPersistence()
                )
            )
            return
        }
#endif
        _appState = StateObject(wrappedValue: AppState.live())
    }

    private var launchArguments: [String] {
        ProcessInfo.processInfo.arguments
    }

    private var shouldShowQuickStart: Bool {
        guard !launchArguments.contains("-skip-onboarding") else { return false }
        if launchArguments.contains("-force-onboarding") {
            return !hasDismissedForcedQuickStart
        }
        return !hasCompletedQuickStart
    }

    private var shouldSkipIdentity: Bool {
        launchArguments.contains("-skip-onboarding")
            || launchArguments.contains("-skip-auth")
    }

    private var route: RootRoute {
        if shouldShowQuickStart {
            return .quickStart
        }
        if !shouldSkipIdentity && !profileStore.isSignedIn {
            return .signIn
        }
        return .app
    }

    var body: some View {
        ZStack {
            PaperBackground()

            routedContent
            .id(route)
            .transition(rootTransition)
        }
        .animation(
            reduceMotion ? .easeOut(duration: 0.14) : PQMotion.navigation,
            value: route
        )
        .tint(PQColor.forest)
        .environmentObject(appState)
        .environmentObject(profileStore)
        .environmentObject(classroomStore)
    }

    @ViewBuilder
    private var routedContent: some View {
#if DEBUG
        if launchArguments.contains("-ui-test-plant-recognition") {
            QuestFlowView(
                quest: SampleContent.flagshipQuest,
                initialSession: plantRecognitionTestSession
            )
        } else if launchArguments.contains("-ui-test-plant-recognition-picker") {
            QuestFlowView(
                quest: SampleContent.flagshipQuest,
                initialSession: plantRecognitionPickerTestSession
            )
        } else if launchArguments.contains("-ui-test-quest-briefing") {
            QuestFlowView(
                quest: SampleContent.flagshipQuest,
                initialSession: QuestSession(questID: SampleContent.flagshipQuest.id)
            )
        } else if launchArguments.contains("-ui-test-evidence-review") {
            EvidenceReviewView(
                evidence: SampleContent.flagshipQuest.evidence[1],
                photoPath: nil,
                onComplete: { _ in }
            )
        } else if launchArguments.contains("-ui-test-free-observation-photo") {
            PlantObservationFlowView(initialPhotoImageName: "PlantChineseElm")
        } else if launchArguments.contains("-ui-test-observation-record-photo") {
            UITestObservationRecordFixture()
        } else if launchArguments.contains("-ui-test-seasonal-observation-detail") {
            UITestSeasonalObservationDetailFixture()
        } else if launchArguments.contains("-ui-test-free-observation") {
            PlantObservationFlowView()
        } else {
            standardRoutedContent
        }
#else
        standardRoutedContent
#endif
    }

    @ViewBuilder
    private var standardRoutedContent: some View {
        switch route {
        case .quickStart:
            QuickStartView {
                hasCompletedQuickStart = true
                hasDismissedForcedQuickStart = true
            }
        case .signIn:
            IdentityGatewayView()
        case .app:
            AppShellView()
        }
    }

#if DEBUG
    private var plantRecognitionTestSession: QuestSession {
        var session = QuestSession(questID: SampleContent.flagshipQuest.id)
        session.stage = .plantRecognition
        session.investigationMode = .demo
        session.selectHostPlant("chinese-elm")
        return session
    }

    private var plantRecognitionPickerTestSession: QuestSession {
        var session = QuestSession(questID: SampleContent.flagshipQuest.id)
        session.stage = .plantRecognition
        session.investigationMode = .demo
        session.usesPresetMedia = true
        return session
    }
#endif

    private var rootTransition: AnyTransition {
        // Root routes do not have a meaningful forward/backward direction.
        // Crossfade keeps the current surface stable when signing out or
        // switching identity instead of implying a misleading push direction.
        .asymmetric(insertion: .opacity, removal: .identity)
    }

}

#if DEBUG
@MainActor
private final class UITestProgressPersistence: ProgressPersistence {
    private var snapshot: ProgressSnapshot?

    func load() throws -> ProgressSnapshot? {
        snapshot
    }

    func save(_ snapshot: ProgressSnapshot) throws {
        self.snapshot = snapshot
    }
}

private struct UITestObservationRecordFixture: View {
    @State private var photoPath: String?

    var body: some View {
        ZStack {
            PaperBackground()
            PlantObservationRecordCard(record: record, onOpen: {})
                .padding(PQSpacing.md)
        }
        .task {
            guard photoPath == nil, let image = UIImage(named: "PlantChineseElm") else { return }
            photoPath = try? EvidencePhotoStore.save(
                image,
                questID: "observation-record-ui-test",
                evidenceID: "thumbnail-bounds"
            )
        }
    }

    private var record: PlantObservationRecord {
        PlantObservationRecord(
            id: "observation-record-ui-test",
            createdAt: Date(timeIntervalSince1970: 1_786_085_760),
            source: .photoLibrary,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [:],
            note: "",
            locationName: "校园内",
            photoPath: photoPath,
            identityConfirmed: true
        )
    }
}

private struct UITestSeasonalObservationDetailFixture: View {
    private let records: [PlantObservationRecord] = [
        PlantObservationRecord(
            id: "season-spring",
            createdAt: Self.date(year: 2026, month: 4, day: 12),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [
                PlantRecognitionTrait.leafShape.rawValue: "嫩叶尚未完全展开",
                PlantRecognitionTrait.leafMargin.rawValue: "细锯齿"
            ],
            note: "枝端刚出现嫩叶。",
            locationName: "图书馆花园",
            photoPath: nil,
            seriesID: "seasonal-elm",
            phenologyMarkers: [.newLeaf, .flowerBud],
            identityConfirmed: true
        ),
        PlantObservationRecord(
            id: "season-summer",
            createdAt: Self.date(year: 2026, month: 7, day: 18),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [
                PlantRecognitionTrait.leafShape.rawValue: "卵形至椭圆形",
                PlantRecognitionTrait.leafMargin.rawValue: "单锯齿"
            ],
            note: "树冠浓密，叶片已经展开。",
            locationName: "图书馆花园",
            photoPath: nil,
            seriesID: "seasonal-elm",
            phenologyMarkers: [.matureLeaf],
            identityConfirmed: true
        ),
        PlantObservationRecord(
            id: "season-autumn",
            createdAt: Self.date(year: 2026, month: 10, day: 9),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [
                PlantRecognitionTrait.leafShape.rawValue: "卵形至椭圆形",
                PlantRecognitionTrait.leafMargin.rawValue: "单锯齿"
            ],
            note: "部分叶片开始变黄。",
            locationName: "图书馆花园",
            photoPath: nil,
            seriesID: "seasonal-elm",
            phenologyMarkers: [.changingLeaf, .fruiting],
            identityConfirmed: true
        ),
        PlantObservationRecord(
            id: "season-winter",
            createdAt: Self.date(year: 2027, month: 1, day: 16),
            source: .notesOnly,
            hypothesisPlantID: "chinese-elm",
            traitObservations: [
                PlantRecognitionTrait.leafShape.rawValue: "枝条清晰可见",
                PlantRecognitionTrait.leafMargin.rawValue: "暂时无法观察"
            ],
            note: "叶片稀疏，可以看清枝条结构。",
            locationName: "图书馆花园",
            photoPath: nil,
            seriesID: "seasonal-elm",
            phenologyMarkers: [.sparseOrFallenLeaf],
            identityConfirmed: true
        )
    ]

    var body: some View {
        PlantObservationDetailView(
            record: records.last!,
            records: records,
            onRevisit: { _ in },
            onDelete: { _ in }
        )
    }

    private static func date(year: Int, month: Int, day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar.date(
            from: DateComponents(year: year, month: month, day: day)
        )!
    }
}
#endif

#Preview {
    ContentView()
}
