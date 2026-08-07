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
            reduceMotion ? .easeOut(duration: 0.14) : PQMotion.page,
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
        if reduceMotion {
            return .opacity
        }
        return .asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal: .identity
        )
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
            photoPath: photoPath
        )
    }
}
#endif

#Preview {
    ContentView()
}
