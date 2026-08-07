import SwiftUI
import UIKit

private struct PendingPhotoReview: Identifiable {
    let id = UUID()
    let image: UIImage
    let evidenceID: String
    let quality: EvidencePhotoQuality
}

private struct PendingEvidenceCollection: Identifiable {
    let id = UUID()
    let evidence: Evidence
    let photoPath: String?
}

private struct PendingEvidenceReview: Identifiable {
    let id = UUID()
    let evidence: Evidence
    let photoPath: String?
}

private struct PendingAcceptedPhoto {
    let image: UIImage
    let evidenceID: String
}

struct InvestigationInterruptionResponse: Equatable {
    let shouldCancelCapture: Bool
    let trackingIssue: ARTrackingIssue?
}

enum InvestigationLifecyclePolicy {
    static func interruptionResponse(
        stage: QuestStage,
        mode: InvestigationMode,
        isCapturing: Bool,
        isCommittingEvidence: Bool
    ) -> InvestigationInterruptionResponse {
        guard stage == .investigating else {
            return InvestigationInterruptionResponse(
                shouldCancelCapture: false,
                trackingIssue: nil
            )
        }
        return InvestigationInterruptionResponse(
            shouldCancelCapture: isCapturing && !isCommittingEvidence,
            trackingIssue: mode == .augmentedReality ? .interrupted : nil
        )
    }
}

enum QuestFlowTransitionDirection: Equatable {
    case forward
    case backward
}

enum QuestFlowTransitionPolicy {
    static func direction(
        from previousStage: QuestStage,
        to currentStage: QuestStage
    ) -> QuestFlowTransitionDirection {
        guard
            let previousIndex = QuestStage.allCases.firstIndex(of: previousStage),
            let currentIndex = QuestStage.allCases.firstIndex(of: currentStage)
        else {
            return .forward
        }
        return currentIndex < previousIndex ? .backward : .forward
    }
}

private struct TemplateMissionCard: View {
    let quest: Quest

    private var playbook: QuestTemplatePlaybook { quest.template.playbook }
    private var story: QuestStoryArc { quest.template.storyArc }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "envelope.open.fill")
                    .font(.headline.bold())
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(
                        LinearGradient(
                            colors: [PQColor.sky, PQColor.forestSolid],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 13)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(story.sender)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("委托你担任「\(story.role)」")
                        .font(.caption)
                        .foregroundStyle(PQColor.terracotta)
                }
            }

            Text(story.dispatch)
                .font(.subheadline)
                .foregroundStyle(PQColor.ink)
                .lineSpacing(3)

            Text(story.stakes)
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                .padding(.leading, 11)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(PQColor.sunlight)
                        .frame(width: 3)
                }

            Divider()
                .overlay(PQColor.forest.opacity(0.12))

            HStack {
                Text("调查方法 · \(playbook.title)")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.forest)
                Spacer()
                Text(playbook.subtitle)
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            HStack(spacing: 5) {
                ForEach(Array(playbook.steps.enumerated()), id: \.element.id) { index, step in
                    VStack(spacing: 6) {
                        Image(systemName: step.symbol)
                            .font(.caption.bold())
                            .foregroundStyle(index == 0 ? .white : PQColor.forest)
                            .frame(width: 31, height: 31)
                            .background(
                                index == 0 ? PQColor.forestSolid : PQColor.sprout.opacity(0.18),
                                in: Circle()
                            )
                        Text(step.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(PQColor.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }
                    .frame(maxWidth: .infinity)

                    if index < playbook.steps.count - 1 {
                        Image(systemName: "chevron.right")
                            .font(.caption2.bold())
                            .foregroundStyle(PQColor.moss.opacity(0.55))
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Label(playbook.learningGoal, systemImage: "scope")
                Label(story.closing, systemImage: "flag.checkered")
            }
            .font(.caption)
            .foregroundStyle(PQColor.mutedInk)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    PQColor.skySurface.opacity(0.92),
                    PQColor.sproutSurface.opacity(0.88)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(PQColor.sky.opacity(0.18), lineWidth: 1)
        }
    }
}

private struct FieldObservationGuide {
    let focus: String
    let describe: String
    let boundary: String

    static func guide(for evidence: Evidence) -> FieldObservationGuide {
        switch evidence.id {
        case "edge":
            FieldObservationGuide(
                focus: "沿完整叶缘找到损伤起点",
                describe: "说清弧线是否连续、边缘是否平滑",
                boundary: "缺口轮廓只能缩小范围，不能单独定案"
            )
        case "underside":
            FieldObservationGuide(
                focus: "看叶脉交界、叶柄和卷曲处",
                describe: "记录看见了什么，也记录没有看见什么",
                boundary: "“没发现”不等于“绝对没有”"
            )
        case "ground":
            FieldObservationGuide(
                focus: "把受损高度与地面环境放在一起看",
                describe: "记录干湿、遮阴和损伤集中位置",
                boundary: "环境只说明活动条件，不直接等于动物身份"
            )
        case "control", "spring-control":
            FieldObservationGuide(
                focus: "在同一株或同种植物上找对照",
                describe: "只比较一个变量：叶缘、芽鳞或位置",
                boundary: "对照用于排除天然差异，不替代其他证据"
            )
        case "bud-position":
            FieldObservationGuide(
                focus: "沿枝条看顶芽、侧芽和朝向",
                describe: "记录新芽集中在哪一侧、哪个位置",
                boundary: "分布能提示环境影响，仍需光照对照"
            )
        case "bud-scale":
            FieldObservationGuide(
                focus: "放大芽鳞边缘，不触碰嫩芽",
                describe: "记录紧闭、松开还是已露出嫩叶",
                boundary: "芽鳞说明萌动阶段，不单独说明原因"
            )
        case "sun-direction":
            FieldObservationGuide(
                focus: "比较朝向、遮挡与光照时段",
                describe: "记录哪一侧先晒到太阳、持续多久",
                boundary: "方向是线索，需要同种植物对照"
            )
        case "leaf-arrangement":
            FieldObservationGuide(
                focus: "沿一段枝条看多个叶柄连接点",
                describe: "判断互生、对生还是轮生",
                boundary: "一片落叶无法判断叶序"
            )
        case "leaf-margin":
            FieldObservationGuide(
                focus: "逆光看整圈叶缘是否重复同一纹样",
                describe: "记录全缘、锯齿或局部破损",
                boundary: "局部伤口不能当作植物天生叶缘"
            )
        case "leaf-vein":
            FieldObservationGuide(
                focus: "从叶柄向叶尖追踪主脉与侧脉",
                describe: "记录三出脉、羽状脉等分叉方式",
                boundary: "颜色会受光线影响，叶脉通常更稳定"
            )
        case "leaf-texture":
            FieldObservationGuide(
                focus: "只用目测比较厚薄、光泽和卷曲",
                describe: "用相同光线和角度比较两片叶",
                boundary: "不采摘、不揉搓，质感需与叶序叶脉合用"
            )
        default:
            FieldObservationGuide(
                focus: evidence.instruction,
                describe: "把看到的现象写成可复述的描述",
                boundary: "先记录观察，解释留到证据比较阶段"
            )
        }
    }
}

private enum ReasoningKnowledgePolicy {
    static func comparisonQuestion(for suspect: Suspect) -> String {
        switch suspect.id {
        case "caterpillar": "找不规则啃痕、虫粪或幼虫；若这些都缺席，只能降低可能，不能直接排除。"
        case "beetle": "找贯穿叶片的孔洞或参差缺刻，并核对是否在不同高度重复出现。"
        case "slug": "找较平滑的弧形缺口，再核对近地、潮湿等活动条件；两类证据要同时出现。"
        case "mechanical": "找撕裂、折痕和受力方向；风折或踩踏通常不像连续啃食。"
        case "sunlight": "比较朝向、遮挡和同种植物，判断萌芽差异是否随光照一起变化。"
        case "different-species": "先核对两株是否同种；若同种在不同光照下仍不同步，这个解释会减弱。"
        case "watering": "寻找土壤湿度、浇灌范围等直接痕迹，不能只凭“长得快”反推浇水。"
        case "damage": "检查枝条折损、芽体受伤和局部异常；受损通常造成延迟，而不是整侧提前。"
        case "camphor-osmanthus": "用互生/对生、三出脉和叶缘锯齿交叉区分，不用颜色猜名称。"
        case "same-camphor", "same-osmanthus": "如果是同种，两份样本的叶序、叶脉与叶缘应大体一致。"
        case "privet-loquat": "质感相似不能定名，还要检查叶序和叶脉是否同时吻合。"
        default: "先读它的常见特征，再把每条现场观察分别标为更符合、不符合或不能确定。"
        }
    }

    static func inference(for evidence: Evidence, suspect: Suspect) -> EvidenceInference? {
        guard ["caterpillar", "beetle", "slug", "mechanical"].contains(suspect.id) else {
            return nil
        }

        let relation: EvidenceRelation
        let feedback: String

        switch (suspect.id, evidence.id) {
        case ("caterpillar", "edge"):
            relation = .conflicts
            feedback = "毛毛虫常留下方向多变的不规则啃痕；连续、较平滑的弧形缺口不典型。"
        case ("caterpillar", "underside"):
            relation = .conflicts
            feedback = "没有看到幼虫、虫卵或虫粪会削弱这项假设，但一次没发现仍不能绝对排除。"
        case ("caterpillar", "ground"):
            relation = .uncertain
            feedback = "毛毛虫可出现在不同高度，潮湿近地并不是它独有的活动证据。"
        case ("caterpillar", "control"):
            relation = .uncertain
            feedback = "对照叶能证明缺口是后来形成的，却不能区分毛毛虫与其他取食者。"
        case ("beetle", "edge"):
            relation = .conflicts
            feedback = "甲虫更常形成贯穿叶面的孔洞或参差缺刻，与连续平滑弧线不完全吻合。"
        case ("beetle", "underside"):
            relation = .uncertain
            feedback = "未发现虫体只能说明当前画面没有直接活动证据，不能单凭这一点排除甲虫。"
        case ("beetle", "ground"):
            relation = .uncertain
            feedback = "近地和湿润不是甲虫损伤的稳定识别特征，这条证据区分力较弱。"
        case ("beetle", "control"):
            relation = .uncertain
            feedback = "完整叶说明这是后天损伤，但不同动物都可能造成后天损伤。"
        case ("slug", "edge"):
            relation = .supports
            feedback = "较平滑的连续弧形缺口符合软体动物取食，但还要寻找环境证据。"
        case ("slug", "underside"):
            relation = .uncertain
            feedback = "没有虫卵或幼虫有助于排查部分昆虫，却不能直接证明软体动物出现过。"
        case ("slug", "ground"):
            relation = .supports
            feedback = "损伤靠近地面且环境湿润，与蜗牛或蛞蝓偏好的活动条件相符。"
        case ("slug", "control"):
            relation = .uncertain
            feedback = "对照叶支持“后来发生取食”，但不能单独确认是哪一种动物。"
        case ("mechanical", "edge"):
            relation = .conflicts
            feedback = "机械损伤常见尖锐撕裂、折痕或统一受力方向，不像连续圆弧缺口。"
        case ("mechanical", "underside"):
            relation = .uncertain
            feedback = "没有虫体与机械损伤并不矛盾，但缺少受力痕迹时也不足以支持它。"
        case ("mechanical", "ground"):
            relation = .uncertain
            feedback = "近地叶可能被踩碰，湿润环境却不能解释撕裂方式，需要继续看缺口形态。"
        case ("mechanical", "control"):
            relation = .uncertain
            feedback = "对照叶证明损伤是后来的，但虫咬和机械作用都属于后天损伤。"
        default:
            return nil
        }

        return EvidenceInference(
            evidenceID: evidence.id,
            suspectID: suspect.id,
            expectedRelation: relation,
            feedback: feedback
        )
    }
}

struct QuestFlowView: View {
    let quest: Quest
    let onQuestCompleted: (QuestSession) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var appState: AppState
    @AppStorage("demoModeEnabled") private var demoModeEnabled = true
    @State private var session: QuestSession
    @State private var showExitConfirmation = false
    @State private var investigationMode: InvestigationMode = .demo
    @State private var isARAreaLocked = false
    @State private var arResetToken = 0
    @State private var arRecoveryToken = 0
    @State private var arGuidance = "缓慢移动镜头，轻点植物附近的地面。"
    @State private var arTrackingIssue: ARTrackingIssue?
    @State private var arClueGuidance: ARClueGuidanceState = .finding
    @State private var arPlacedEvidenceIndex: Int?
    @State private var selectedObservationLens: ObservationLens?
    @State private var isVirtualMagnifierEnabled = false
    @State private var captureRequestToken = 0
    @State private var plantCaptureRequestToken = 0
    @State private var isCapturing = false
    @State private var isPlantCapturing = false
    @State private var wasCaptureInterrupted = false
    @State private var pendingCameraMode: InvestigationMode?
    @State private var cameraAccessIssue: CameraAccessStatus?
    @State private var captureError: String?
    @State private var plantCaptureError: String?
    @State private var pendingPlantPhotoPath: String?
    @State private var showDemoFallback = false
    @State private var pendingPhotoReview: PendingPhotoReview?
    @State private var pendingAcceptedPhoto: PendingAcceptedPhoto?
    @State private var pendingEvidenceCollection: PendingEvidenceCollection?
    @State private var deferredTraceCollection: PendingEvidenceCollection?
    @State private var showTraceComparison = false
    @State private var pendingTraceEvidenceID: String?
    @State private var pendingTracePhotoPath: String?
    @State private var pendingEvidenceReview: PendingEvidenceReview?
    @State private var deferredReviewCollection: PendingEvidenceCollection?
    @State private var unlockedAchievementDuringCompletion = false
    @State private var persistenceTask: Task<Void, Never>?
    @State private var transitionDirection: QuestFlowTransitionDirection = .forward
    @State private var displayedStage: QuestStage
    @State private var transitionTargetStage: QuestStage?
    @State private var transitionProgress: CGFloat = 0
    @State private var transitionTask: Task<Void, Never>?
    @GestureState private var edgeBackTranslation: CGFloat = 0
    @State private var captureGuideFrame: CGRect = .zero
    @State private var sessionBeforeEntry: QuestSession?
    @State private var hasCapturedEntrySession = false
    @State private var shouldPersistOnDisappear = true
    @State private var shouldDismissAfterExitSheet = false
    private let loadsStoredSessionOnAppear: Bool

    init(
        quest: Quest,
        initialSession: QuestSession? = nil,
        onQuestCompleted: @escaping (QuestSession) -> Void = { _ in }
    ) {
        let entrySession = initialSession ?? QuestSession(questID: quest.id)
        self.quest = quest
        self.onQuestCompleted = onQuestCompleted
        loadsStoredSessionOnAppear = initialSession == nil
        _session = State(initialValue: entrySession)
        _displayedStage = State(initialValue: entrySession.stage)
    }

    var body: some View {
        stageViewport
        .sheet(
            isPresented: $showExitConfirmation,
            onDismiss: finishPendingQuestDismissal
        ) {
            InvestigationExitSheet(
                quest: quest,
                session: session,
                onSaveAndExit: {
                    appState.saveActiveSession(session)
                    shouldDismissAfterExitSheet = true
                    showExitConfirmation = false
                },
                onExitWithoutSaving: discardChangesAndExit,
                onContinue: {
                    showExitConfirmation = false
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
            .presentationBackground(PQColor.fieldPaper)
        }
        .sheet(
            isPresented: Binding(
                get: { pendingCameraMode != nil },
                set: { if !$0 { pendingCameraMode = nil } }
            )
        ) {
            CameraAccessExplanationView(
                mode: pendingCameraMode ?? .camera,
                onContinue: {
                    let mode = pendingCameraMode ?? .camera
                    pendingCameraMode = nil
                    requestCameraAndBegin(mode)
                },
                onUseDemo: {
                    pendingCameraMode = nil
                    beginPresetPlantRecognition(useAR: false)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .alert(
            "无法使用相机",
            isPresented: Binding(
                get: { cameraAccessIssue != nil },
                set: { if !$0 { cameraAccessIssue = nil } }
            )
        ) {
            if cameraAccessIssue == .denied {
                Button("前往系统设置") {
                    cameraAccessIssue = nil
                    openAppSettings()
                }
            }
            Button("使用预置现场") {
                cameraAccessIssue = nil
                beginPresetPlantRecognition(useAR: false)
            }
            Button("暂不开始", role: .cancel) {}
        } message: {
            Text(cameraAccessMessage)
        }
        .alert(
            "照片未保存",
            isPresented: Binding(
                get: { captureError != nil },
                set: { if !$0 { captureError = nil } }
            )
        ) {
            Button("跳过照片并记录观察") {
                let evidence = quest.evidence[session.evidenceIndex]
                captureError = nil
                beginEvidenceCollection(evidence, photoPath: nil)
            }
            Button("重新拍摄", role: .cancel) {
                isCapturing = false
                captureError = nil
            }
        } message: {
            Text(captureError ?? "请重新拍摄，或先记录文字观察。")
        }
        .alert(
            "植物照片需要更清楚",
            isPresented: Binding(
                get: { plantCaptureError != nil },
                set: { if !$0 { plantCaptureError = nil } }
            )
        ) {
            Button("继续使用这张照片") {
                plantCaptureError = nil
                plantPhotoWasAccepted()
            }
            .disabled(pendingPlantPhotoPath == nil)
            Button("重新拍摄", role: .cancel) {
                isPlantCapturing = false
                plantCaptureError = nil
            }
        } message: {
            Text(plantCaptureError ?? "请让整株植物和叶片细节都保持清楚。")
        }
        .fullScreenCover(
            isPresented: $showTraceComparison,
            onDismiss: beginDeferredTraceCollection
        ) {
            TraceComparisonView(photoPath: pendingTracePhotoPath) { pattern in
                finishTraceComparison(pattern: pattern)
            }
        }
        .fullScreenCover(
            item: $pendingEvidenceReview,
            onDismiss: beginDeferredEvidenceReview
        ) { review in
            EvidenceReviewView(
                evidence: review.evidence,
                photoPath: review.photoPath
            ) { choice in
                finishEvidenceReview(review, choice: choice)
            }
        }
        .sheet(
            item: $pendingPhotoReview,
            onDismiss: commitPendingAcceptedPhoto
        ) { review in
            PhotoQualityReviewView(
                image: review.image,
                quality: review.quality,
                onRetake: {
                    pendingPhotoReview = nil
                },
                onUsePhoto: { acceptedImage in
                    pendingAcceptedPhoto = PendingAcceptedPhoto(
                        image: acceptedImage,
                        evidenceID: review.evidenceID
                    )
                    pendingPhotoReview = nil
                }
            )
            .interactiveDismissDisabled()
        }
        .onAppear {
            if !hasCapturedEntrySession {
                sessionBeforeEntry = appState.activeSession(for: quest.id)
                hasCapturedEntrySession = true
            }
            if
                loadsStoredSessionOnAppear,
                let savedSession = appState.activeSession(for: quest.id)
            {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    transitionTask?.cancel()
                    transitionTargetStage = nil
                    transitionProgress = 0
                    session = savedSession
                    displayedStage = savedSession.stage
                    investigationMode = savedSession.investigationMode ?? .demo
                }
            }
            if session.stage == .investigating {
                AudioFeedback.startAmbientNature()
            }
        }
        .onChange(of: session) {
            let snapshot = session
            if snapshot.stage == .investigating {
                AudioFeedback.startAmbientNature()
            } else {
                AudioFeedback.stopAmbientNature()
            }
            persistenceTask?.cancel()
            persistenceTask = Task {
                try? await Task.sleep(for: .milliseconds(240))
                guard !Task.isCancelled else { return }
                appState.saveActiveSession(snapshot)
            }
        }
        .onChange(of: scenePhase) {
            handleScenePhaseChange(scenePhase)
        }
        .onChange(of: arPlacedEvidenceIndex) { _, newValue in
            if newValue == nil {
                selectedObservationLens = nil
            }
        }
        .onDisappear {
            persistenceTask?.cancel()
            transitionTask?.cancel()
            AudioFeedback.stopAmbientNature()
            if shouldPersistOnDisappear, session.stage != .completed {
                appState.saveActiveSession(session)
            }
        }
    }

    private var stageViewport: some View {
        GeometryReader { geometry in
            ZStack {
                transitionBackdrop

                ForEach(renderedStages, id: \.self) { stage in
                    screen(for: stage)
                        .frame(
                            width: geometry.size.width,
                            height: geometry.size.height
                        )
                        .offset(
                            x: horizontalOffset(
                                for: stage,
                                containerWidth: geometry.size.width
                            )
                        )
                        .opacity(opacity(for: stage))
                        .zIndex(stage == activeOverlayStage ? 1 : 0)
                        .allowsHitTesting(activeOverlayStage == nil)
                        .accessibilityHidden(
                            activeOverlayStage != nil
                                && stage != activeOverlayStage
                        )
                }

                if canUseInteractiveBackGesture {
                    HStack(spacing: 0) {
                        Color.clear
                            .frame(width: 24)
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .gesture(
                                edgeBackGesture(
                                    containerWidth: geometry.size.width
                                )
                            )

                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .zIndex(2)
                }
            }
        }
    }

    private var transitionBackdrop: some View {
        LinearGradient(
            colors: [
                PQColor.fieldPaper,
                PQColor.sproutSurface.opacity(0.82),
                PQColor.parchment
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }

    private var renderedStages: [QuestStage] {
        guard
            let activeOverlayStage,
            activeOverlayStage != displayedStage
        else {
            return [displayedStage]
        }
        return [displayedStage, activeOverlayStage]
    }

    private var activeOverlayStage: QuestStage? {
        transitionTargetStage ?? interactiveBackStage
    }

    private var interactiveBackStage: QuestStage? {
        guard
            transitionTargetStage == nil,
            edgeBackTranslation > 0,
            canUseInteractiveBackGesture
        else {
            return nil
        }
        return previousSession?.stage
    }

    private var previousSession: QuestSession? {
        var previous = session
        return previous.returnToPreviousStage() ? previous : nil
    }

    private var canUseInteractiveBackGesture: Bool {
        guard
            transitionTargetStage == nil,
            session.stage == displayedStage,
            let previousStage = previousSession?.stage,
            !showExitConfirmation,
            pendingCameraMode == nil,
            cameraAccessIssue == nil,
            pendingPhotoReview == nil,
            pendingEvidenceCollection == nil,
            !showTraceComparison
        else {
            return false
        }

        // MapKit, ARKit and camera previews own horizontal gestures and native
        // render surfaces. Keep the edge recognizer off those stages instead of
        // competing with, or translating, the live surface.
        return !stageHostsLiveSurface(displayedStage)
            && !stageHostsLiveSurface(previousStage)
    }

    private func horizontalOffset(
        for stage: QuestStage,
        containerWidth: CGFloat
    ) -> CGFloat {
        guard stage == activeOverlayStage else { return 0 }

        if transitionTargetStage != nil {
            guard !transitionUsesFade(to: stage) else { return 0 }
            let origin = transitionDirection == .forward
                ? containerWidth
                : -containerWidth
            return origin * (1 - transitionProgress)
        }

        return -containerWidth
            + min(max(edgeBackTranslation, 0), containerWidth)
    }

    private func opacity(for stage: QuestStage) -> Double {
        guard
            stage == transitionTargetStage,
            transitionUsesFade(to: stage)
        else {
            return 1
        }
        return Double(min(max(transitionProgress, 0), 1))
    }

    private func transitionUsesFade(to targetStage: QuestStage) -> Bool {
        reduceMotion
            || stageHostsLiveSurface(displayedStage)
            || stageHostsLiveSurface(targetStage)
    }

    private func stageHostsLiveSurface(_ stage: QuestStage) -> Bool {
        switch stage {
        case .locating, .plantRecognition, .investigating, .spatialConclusion:
            return true
        case .briefing, .reviewingEvidence, .reasoning, .conclusion, .completed:
            return false
        }
    }

    private func edgeBackGesture(containerWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .local)
            .updating($edgeBackTranslation) { value, translation, _ in
                guard
                    value.translation.width > 0,
                    abs(value.translation.width)
                        > abs(value.translation.height) * 1.1
                else {
                    return
                }
                translation = min(value.translation.width, containerWidth)
            }
            .onEnded { value in
                guard
                    value.translation.width > 0,
                    abs(value.translation.width)
                        > abs(value.translation.height) * 1.1,
                    let previousSession
                else { return }

                let width = max(containerWidth, 1)
                let progress = min(max(value.translation.width / width, 0), 1)
                let projectedProgress = min(
                    max(value.predictedEndTranslation.width / width, 0),
                    1
                )
                let shouldComplete = progress >= 0.34
                    || projectedProgress >= 0.58

                prepareStageOverlay(
                    target: previousSession.stage,
                    direction: .backward,
                    initialProgress: progress
                )

                if shouldComplete {
                    applyReturnedSession(previousSession)
                }

                animatePreparedStageOverlay(
                    to: previousSession.stage,
                    completesTransition: shouldComplete
                )
            }
    }

    @ViewBuilder
    private func screen(for stage: QuestStage) -> some View {
        switch stage {
        case .briefing:
            briefing
        case .locating:
            locating
        case .plantRecognition:
            plantRecognition
        case .investigating:
            investigation
        case .reviewingEvidence:
            evidenceReview
        case .reasoning:
            reasoning
        case .spatialConclusion:
            spatialConclusion
        case .conclusion:
            conclusionDossier
        case .completed:
            completion
        }
    }

    private var briefing: some View {
        QuestPageContainer(onClose: { showExitConfirmation = true }) {
            VStack(alignment: .leading, spacing: PQSpacing.lg) {
                dossierArtwork

                VStack(alignment: .leading, spacing: PQSpacing.sm) {
                    SectionEyebrow(text: quest.caseNumber)
                    Text(quest.title)
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text(quest.hook)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(PQColor.forest)
                }

                Text(quest.briefing)
                    .font(.body)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineSpacing(5)

                TemplateMissionCard(quest: quest)

                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: PQSpacing.sm) {
                        briefingFacts
                    }
                } else {
                    HStack(spacing: PQSpacing.sm) {
                        briefingFacts
                    }
                }

                PrivacyNote()

                Button("接受委托，前往现场") {
                    performStageTransition { $0.begin() }
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }
        }
    }

    private var dossierArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28)
                .fill(
                    LinearGradient(
                        colors: [PQColor.sprout.opacity(0.65), PQColor.forestSolid.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Image(systemName: quest.symbol)
                .font(.system(size: 138))
                .foregroundStyle(.white.opacity(0.78))
                .rotationEffect(.degrees(-18))

            Circle()
                .stroke(.white.opacity(0.88), style: StrokeStyle(lineWidth: 3, dash: [8, 7]))
                .frame(width: 134, height: 134)
                .offset(x: 38, y: 8)

            VStack {
                Spacer()
                HStack {
                    Label("待调查", systemImage: "exclamationmark.magnifyingglass")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.ink)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(PQColor.sunlight, in: Capsule())
                    Spacer()
                }
            }
            .padding(PQSpacing.md)
        }
        .frame(height: 230)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("一片边缘残缺的叶片，等待调查")
    }

    private var locating: some View {
        QuestPageContainer(
            onBack: returnToPreviousStage,
            onClose: { showExitConfirmation = true }
        ) {
            VStack(alignment: .leading, spacing: PQSpacing.lg) {
                VStack(alignment: .leading, spacing: PQSpacing.xs) {
                    SectionEyebrow(text: "前往现场")
                    Text("\(quest.location)调查点")
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text("先认识这株植物，再开始后续调查。")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }

                CampusQuestMap(initialQuestID: quest.id)
                    .frame(height: 390)

                VStack(alignment: .leading, spacing: PQSpacing.sm) {
                    Label("过程与真实调查一致", systemImage: "checkmark.shield.fill")
                        .font(.headline)
                        .foregroundStyle(PQColor.forest)
                    Text("演示任务必须先进入 AR 放置观察钉；示例照片只替代拍摄，不会跳过观察、比较和推理。")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)

                    HStack(spacing: 8) {
                        FieldEntryRole(
                            title: "手机负责",
                            detail: "定位观察点 · 放大 · 保存轨迹",
                            symbol: "arkit"
                        )
                        FieldEntryRole(
                            title: "学生负责",
                            detail: "描述特征 · 比较 · 解释",
                            symbol: "person.fill.checkmark"
                        )
                    }
                }
                .paperCard()

                VStack(spacing: PQSpacing.sm) {
                    if demoModeEnabled, ARInvestigationView.isSupported {
                        Button {
                            beginPresetPlantRecognition(useAR: true)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arkit")
                                    .font(.title3.weight(.semibold))
                                    .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("进入 AR 演示现场")
                                        .font(.headline)
                                    Text("真实放置观察钉；需要拍照时载入示例素材")
                                        .font(.caption)
                                        .opacity(0.82)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.title3)
                            }
                            .frame(maxWidth: .infinity, minHeight: 56)
                        }
                        .buttonStyle(PrimaryActionButtonStyle())
                        .accessibilityHint("演示任务中的 AR 为必经观察步骤")
                    }

                    if demoModeEnabled {
                        HStack(spacing: 8) {
                            Rectangle()
                                .fill(PQColor.forest.opacity(0.12))
                                .frame(height: 1)
                            Text("真实调查")
                                .font(.caption2.bold())
                                .foregroundStyle(PQColor.mutedInk)
                                .fixedSize()
                            Rectangle()
                                .fill(PQColor.forest.opacity(0.12))
                                .frame(height: 1)
                        }
                    }

                    if ARInvestigationView.isSupported {
                        Button {
                            session.usesPresetMedia = false
                            prepareCameraEntry(.augmentedReality)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "arkit")
                                    .font(.title3.weight(.semibold))
                                    .frame(width: 28, height: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("进入 AR 现场")
                                        .font(.headline)
                                    Text("在真实植物上放置观察钉，逐幕寻找线索")
                                        .font(.caption)
                                        .opacity(0.82)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "arrow.right.circle.fill")
                                    .font(.title3)
                            }
                            .frame(maxWidth: .infinity, minHeight: 54)
                        }
                        .buttonStyle(.bordered)
                        .tint(PQColor.forest)
                        .accessibilityHint("打开相机与 AR 空间追踪")
                    }

                    if CameraPermission.hasCamera {
                        Button {
                            session.usesPresetMedia = false
                            prepareCameraEntry(.camera)
                        } label: {
                            Label(
                                ARInvestigationView.isSupported
                                    ? "使用普通相机观察"
                                    : "开始认识这株植物",
                                systemImage: "camera.fill"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.bordered)
                    }

                    if showDemoFallback || (demoModeEnabled && !ARInvestigationView.isSupported) {
                        Button {
                            beginPresetPlantRecognition(useAR: false)
                        } label: {
                            Label("设备不支持 AR，使用降级演示", systemImage: "photo.on.rectangle.angled")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 50)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button {
                            withAnimation(
                                PQMotion.respectingReduceMotion(
                                    reduceMotion,
                                    preferred: PQMotion.selection
                                )
                            ) {
                                showDemoFallback = true
                            }
                        } label: {
                            Label(
                                "查看离线认识方案",
                                systemImage: "play.rectangle"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(PQColor.moss)
                    }
                }
            }
        }
    }

    private var plantRecognition: some View {
        ZStack {
            if plantPhotoIsReady {
                plantRecognitionReview
            } else {
                plantRecognitionCapture
            }
        }
        .coordinateSpace(name: InvestigationViewportCoordinateSpace.name)
        .onPreferenceChange(ObservationReticleFramePreferenceKey.self) { frame in
            guard frame.width > 0, frame.height > 0 else { return }
            captureGuideFrame = frame
        }
    }

    private var plantRecognitionCapture: some View {
        ZStack {
            if investigationMode == .augmentedReality {
                ARInvestigationView(
                    purpose: .plantRecognition,
                    isAreaLocked: $isARAreaLocked,
                    guidance: $arGuidance,
                    trackingIssue: $arTrackingIssue,
                    clueGuidance: $arClueGuidance,
                    placedEvidenceIndex: $arPlacedEvidenceIndex,
                    resetToken: arResetToken,
                    recoveryToken: arRecoveryToken,
                    captureRequestToken: plantCaptureRequestToken,
                    activeEvidenceIndex: 0,
                    activeObservationLens: .context,
                    totalEvidenceCount: quest.evidence.count,
                    captureGuideFrame: captureGuideFrame,
                    onCapture: reviewPlantPhoto,
                    onCaptureFailure: { message in
                        isPlantCapturing = false
                        plantCaptureError = message
                    }
                )
                .ignoresSafeArea()
            } else if investigationMode == .camera {
                CameraEvidenceCaptureView(
                    captureRequestToken: plantCaptureRequestToken,
                    zoomFactor: 1,
                    onCapture: reviewPlantPhoto,
                    onFailure: { message in
                        isPlantCapturing = false
                        plantCaptureError = message
                    }
                )
                .ignoresSafeArea()
            } else {
                InvestigationPresetBackdrop(assetName: plantRecognitionFallbackAssetName)
                    .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                plantRecognitionTopBar

                Spacer()

                if investigationMode == .augmentedReality && !isARAreaLocked {
                    VStack(spacing: PQSpacing.sm) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 52, weight: .light))
                        Text("对准整株植物，轻点地面锁定观察位置")
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.34), radius: 8)
                } else if
                    investigationMode == .camera
                        || (investigationMode == .augmentedReality && isARAreaLocked)
                {
                    ObservationReticle(symbol: "leaf.fill")
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: ObservationReticleFramePreferenceKey.self,
                                    value: proxy.frame(
                                        in: .named(
                                            InvestigationViewportCoordinateSpace.name
                                        )
                                    )
                                )
                            }
                        }
                } else {
                    PlantRecognitionPrompt(
                        isLiveAR: investigationMode == .augmentedReality,
                        onCapture: capturePlantPhoto
                    )
                    .padding(.horizontal, PQSpacing.md)
                    .padding(.bottom, 28)
                }

                Spacer(minLength: 0)
            }
        }
    }

    private var plantRecognitionReview: some View {
        GeometryReader { proxy in
            let previewHeight = min(
                proxy.size.width * 0.72,
                proxy.size.height * 0.32
            )

            ZStack {
                InvestigationPresetBackdrop(
                    assetName: plantRecognitionFallbackAssetName,
                    showsFramedPhoto: false
                )
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    plantRecognitionTopBar

                    PlantRecognitionPhotoPreview(
                        photoPath: session.plantRecognitionPhotoPath,
                        fallbackAssetName: plantRecognitionFallbackAssetName
                    )
                    .frame(height: previewHeight)
                    .padding(.horizontal, PQSpacing.md)
                    .padding(.top, 6)

                    ZStack(alignment: .top) {
                        PlantRecognitionBottomSheetBackground()

                        PlantRecognitionWorkbench(
                            plants: recognitionPlants,
                            selectedPlantID: session.selectedHostPlantID,
                            observations: session.plantTraitObservations,
                            photoPath: session.plantRecognitionPhotoPath,
                            showsDemoPhoto: session.usesPresetMedia,
                            onSelectPlant: { plantID in
                                session.selectHostPlant(plantID)
                            },
                            onRecordTrait: { trait, observation in
                                session.recordPlantTrait(trait, observation: observation)
                            },
                            onContinue: finishPlantRecognition
                        )
                        .frame(maxHeight: .infinity, alignment: .top)
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                        .padding(.bottom, max(proxy.safeAreaInsets.bottom, 8))
                    }
                    .padding(.top, 10)
                    .frame(maxHeight: .infinity)
                }
            }
        }
    }

    private var plantRecognitionTopBar: some View {
        PlantRecognitionTopBar(
            isLiveAR: investigationMode == .augmentedReality,
            hasPhoto: plantPhotoIsReady,
            onBack: returnToPreviousStage,
            onReset: resetPlantRecognition,
            onClose: { showExitConfirmation = true }
        )
    }

    private var plantRecognitionFallbackAssetName: String {
        recognitionPlants.first(where: { UIImage(named: $0.imageName) != nil })?.imageName
            ?? "PlantChineseElm"
    }

    private func resetPlantRecognition() {
        session.plantRecognitionPhotoPath = nil
        session.plantTraitObservations = [:]
        session.selectedHostPlantID = nil
        session.plantRecognitionCompleted = false
        pendingPlantPhotoPath = nil
        plantCaptureError = nil
        isPlantCapturing = false
        arTrackingIssue = nil
        arResetToken += 1
    }

    private var investigation: some View {
        let evidence = quest.evidence[session.evidenceIndex]

        return ZStack {
            if investigationMode == .augmentedReality {
                ARInvestigationView(
                    purpose: .evidenceCollection,
                    isAreaLocked: $isARAreaLocked,
                    guidance: $arGuidance,
                    trackingIssue: $arTrackingIssue,
                    clueGuidance: $arClueGuidance,
                    placedEvidenceIndex: $arPlacedEvidenceIndex,
                    resetToken: arResetToken,
                    recoveryToken: arRecoveryToken,
                    captureRequestToken: captureRequestToken,
                    activeEvidenceIndex: session.evidenceIndex,
                    activeObservationLens: quest
                        .fieldMission(at: session.evidenceIndex)
                        .recommendedLens,
                    totalEvidenceCount: quest.evidence.count,
                    captureGuideFrame: captureGuideFrame,
                    onCapture: { image in
                        reviewCapturedImage(image, for: evidence)
                    },
                    onCaptureFailure: { message in
                        isCapturing = false
                        captureError = message
                    }
                )
                .ignoresSafeArea()
            } else if investigationMode == .camera {
                CameraEvidenceCaptureView(
                    captureRequestToken: captureRequestToken,
                    zoomFactor: isVirtualMagnifierEnabled ? 1.6 : 1,
                    onCapture: { image in
                        reviewCapturedImage(image, for: evidence)
                    },
                    onFailure: { message in
                        isCapturing = false
                        captureError = message
                    }
                )
                .ignoresSafeArea()
            } else {
                InvestigationPresetBackdrop(
                    assetName: session.usesPresetMedia && investigationMode == .demo
                        ? demoEvidenceAssetName(for: evidence)
                        : nil
                )
                .ignoresSafeArea()
            }

            if let pendingEvidenceCollection {
                EvidenceCollectionOverlay(
                    evidence: pendingEvidenceCollection.evidence,
                    mission: quest.fieldMission(at: session.evidenceIndex),
                    collectedNumber: session.evidenceIndex + 1,
                    total: quest.evidence.count
                ) {
                    completeEvidenceCollection(id: pendingEvidenceCollection.id)
                }
                .zIndex(20)
            }

            VStack(spacing: 0) {
                InvestigationTopBar(
                    current: session.evidenceIndex,
                    total: quest.evidence.count,
                    isLiveAR: investigationMode == .augmentedReality,
                    onBack: returnToPreviousStage,
                    onReset: {
                        arTrackingIssue = nil
                        arResetToken += 1
                    },
                    onClose: { showExitConfirmation = true }
                )

                Spacer()

                if investigationMode == .camera
                    || (investigationMode == .augmentedReality && isARAreaLocked)
                {
                    ObservationReticle(symbol: evidence.symbol)
                        .background {
                            GeometryReader { proxy in
                                Color.clear.preference(
                                    key: ObservationReticleFramePreferenceKey.self,
                                    value: proxy.frame(
                                        in: .named(
                                            InvestigationViewportCoordinateSpace.name
                                        )
                                    )
                                )
                            }
                        }
                } else if investigationMode == .augmentedReality {
                    VStack(spacing: PQSpacing.sm) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 54, weight: .light))
                        Text("轻点地面锁定调查区域")
                            .font(.headline)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.35), radius: 8)
                }

                Spacer()

                investigationControlPanel(for: evidence)
                    .padding(.horizontal, PQSpacing.md)
                    .safeAreaPadding(.bottom, 8)
                    .padding(.bottom, 8)
            }
        }
        .coordinateSpace(name: InvestigationViewportCoordinateSpace.name)
        .onPreferenceChange(ObservationReticleFramePreferenceKey.self) { frame in
            guard frame.width > 0, frame.height > 0 else { return }
            captureGuideFrame = frame
        }
    }

    private func investigationControlPanel(for evidence: Evidence) -> some View {
        let observationGuide = FieldObservationGuide.guide(for: evidence)
        let fieldMission = quest.fieldMission(at: session.evidenceIndex)
        let fieldProcessStep = if investigationMode == .augmentedReality {
            if !isARAreaLocked {
                0
            } else if arPlacedEvidenceIndex != session.evidenceIndex {
                1
            } else if selectedObservationLens != fieldMission.recommendedLens {
                2
            } else {
                3
            }
        } else {
            2
        }

        return VStack(spacing: 13) {
            if investigationMode == .augmentedReality, let arTrackingIssue {
                ARRecoveryPanel(
                    issue: arTrackingIssue,
                    onRecover: {
                        self.arTrackingIssue = nil
                        arRecoveryToken += 1
                    },
                    onRelocate: {
                        self.arTrackingIssue = nil
                        arResetToken += 1
                    },
                    onUseDemo: {
                        self.arTrackingIssue = nil
                        session.usesPresetMedia = true
                        beginInvestigation(.demo)
                        isARAreaLocked = false
                    }
                )
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }

            InquiryProcessStrip(
                currentStep: fieldProcessStep,
                labels: investigationMode == .augmentedReality
                    ? ["锁定区域", "放观察钉", "选观察镜", "记录描述"]
                    : ["找位置", "用工具", "说特征", "记录证据"]
            )

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: evidence.symbol)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(
                        LinearGradient(
                            colors: [PQColor.mossSolid, PQColor.forestSolid],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 15)
                    )
                    .shadow(color: PQColor.forestSolid.opacity(0.22), radius: 8, y: 4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(
                        investigationMode == .augmentedReality
                            ? fieldMission.actTitle
                            : "观察线索 \(session.evidenceIndex + 1) / \(quest.evidence.count)"
                    )
                        .font(.caption2.bold())
                        .tracking(0.8)
                        .foregroundStyle(PQColor.terracotta)

                    Text(
                        investigationMode == .augmentedReality && !isARAreaLocked
                            ? "建立现场坐标"
                            : investigationMode == .augmentedReality
                                ? "\(fieldMission.markerTitle) · \(evidence.title)"
                                : evidence.title
                    )
                    .font(.title3.bold())
                    .foregroundStyle(PQColor.ink)

                    Text(
                        investigationMode == .augmentedReality && !isARAreaLocked
                            ? arGuidance
                            : investigationMode == .augmentedReality
                                ? fieldMission.storyBeat
                                : evidence.instruction
                    )
                    .font(.subheadline)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if investigationMode != .augmentedReality {
                FieldObservationGuideStrip(guide: observationGuide)
            }

            if investigationMode == .augmentedReality, isARAreaLocked {
                ARFieldMissionCard(
                    mission: fieldMission,
                    isPinPlaced: arPlacedEvidenceIndex == session.evidenceIndex,
                    selectedLens: selectedObservationLens,
                    onSelectLens: { lens in
                        withAnimation(
                            PQMotion.respectingReduceMotion(
                                reduceMotion,
                                preferred: PQMotion.selection
                            )
                        ) {
                            selectedObservationLens = lens
                        }
                        HapticFeedback.selection()
                    }
                )
            }

            if investigationMode != .demo {
                HStack(spacing: 9) {
                    if investigationMode == .camera {
                        Button {
                            withAnimation(
                                PQMotion.respectingReduceMotion(
                                    reduceMotion,
                                    preferred: PQMotion.selection
                                )
                            ) {
                                isVirtualMagnifierEnabled.toggle()
                            }
                            HapticFeedback.hypothesisChanged()
                        } label: {
                            Label(
                                isVirtualMagnifierEnabled ? "恢复 1×" : "细节放大 1.6×",
                                systemImage: isVirtualMagnifierEnabled
                                    ? "minus.magnifyingglass"
                                    : "plus.magnifyingglass"
                            )
                            .font(.caption.bold())
                            .frame(maxWidth: .infinity, minHeight: 42)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(isVirtualMagnifierEnabled ? .white : PQColor.forest)
                        .background(
                            isVirtualMagnifierEnabled
                                ? PQColor.forestSolid
                                : PQColor.sprout.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 13)
                        )
                    } else {
                        Label("观察钉记录位置", systemImage: "mappin.and.ellipse")
                        .font(.caption.bold())
                        .frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundStyle(PQColor.forest)
                        .background(PQColor.sprout.opacity(0.16), in: RoundedRectangle(cornerRadius: 13))
                    }

                    Label(
                        investigationMode == .augmentedReality
                            ? (ARInvestigationView.supportsSceneDepth
                                ? "LiDAR 深度辅助"
                                : "AR 空间标记")
                            : "图像观察",
                        systemImage: investigationMode == .augmentedReality
                            ? "cube.transparent"
                            : "camera.viewfinder"
                    )
                    .font(.caption2.bold())
                    .foregroundStyle(PQColor.mutedInk)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 42)
                    .background(PQColor.paper.opacity(0.54), in: RoundedRectangle(cornerRadius: 13))
                }
            }

            if
                investigationMode == .augmentedReality,
                isARAreaLocked,
                arPlacedEvidenceIndex == session.evidenceIndex
            {
                ARClueGuidancePill(state: arClueGuidance)
            }

            Button {
                collectCurrentEvidence(evidence)
            } label: {
                Label(
                    evidenceActionTitle(for: evidence),
                    systemImage: isCapturing
                        ? "hourglass"
                        : investigationMode == .demo
                            ? "arrow.right.circle.fill"
                            : "camera.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(isEvidenceActionDisabled)
            .opacity(isEvidenceActionDisabled ? 0.48 : 1)
        }
        .padding(18)
        .background {
            if reduceTransparency {
                RoundedRectangle(cornerRadius: 28)
                    .fill(PQColor.fieldPaper)
            } else {
                RoundedRectangle(cornerRadius: 28)
                    .fill(.thinMaterial)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 28)
                .stroke(PQColor.forest.opacity(0.20), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.24), radius: 24, y: 12)
    }

    private var isEvidenceActionDisabled: Bool {
        isCapturing
            || arTrackingIssue != nil
            || (investigationMode == .augmentedReality && !isARAreaLocked)
            || (
                investigationMode == .augmentedReality
                    && isARAreaLocked
                    && arPlacedEvidenceIndex != session.evidenceIndex
            )
            || (
                investigationMode == .augmentedReality
                    && isARAreaLocked
                    && arPlacedEvidenceIndex == session.evidenceIndex
                    && selectedObservationLens
                        != quest.fieldMission(at: session.evidenceIndex).recommendedLens
            )
    }

    private func evidenceActionTitle(for evidence: Evidence) -> String {
        if isCapturing {
            return pendingEvidenceCollection == nil ? "正在保存…" : "正在收入证据袋…"
        }
        if
            investigationMode == .augmentedReality,
            isARAreaLocked,
            arPlacedEvidenceIndex != session.evidenceIndex
        {
            return "先在植物上放置观察钉"
        }
        if
            investigationMode == .augmentedReality,
            isARAreaLocked,
            selectedObservationLens
                != quest.fieldMission(at: session.evidenceIndex).recommendedLens
        {
            return "选择合适的观察镜片"
        }
        if
            session.usesPresetMedia,
            demoEvidenceAssetName(for: evidence) != nil
        {
            return switch evidence.id {
            case "edge": "对齐缺口轮廓"
            case "underside": "核对叶片背面"
            case "ground": "比较环境线索"
            case "control": "对照两片叶子"
            default: "复核这条证据"
            }
        }
        return "收集这条证据"
    }

    private func collectCurrentEvidence(_ evidence: Evidence) {
        if session.usesPresetMedia {
            if
                let assetName = demoEvidenceAssetName(for: evidence),
                let image = UIImage(named: assetName)
            {
                persistCapturedImage(image, for: evidence)
            } else if evidence.id == "edge" {
                presentTraceComparison(for: evidence, photoPath: nil)
            } else {
                beginEvidenceCollection(evidence, photoPath: nil)
            }
        } else if investigationMode == .demo {
            beginEvidenceCollection(evidence, photoPath: nil)
        } else {
            isCapturing = true
            captureRequestToken += 1
        }
    }

    private var evidenceReview: some View {
        QuestPageContainer(
            onBack: returnToPreviousStage,
            onClose: { showExitConfirmation = true }
        ) {
            VStack(alignment: .leading, spacing: PQSpacing.lg) {
                VStack(alignment: .leading, spacing: PQSpacing.xs) {
                    SectionEyebrow(text: "现场证据袋")
                    Text("观察完成")
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text("证据不会替你宣布答案，但会帮助你检验假设。")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }

                templateWorkbench

                VStack(spacing: PQSpacing.sm) {
                    ForEach(Array(quest.evidence.enumerated()), id: \.element.id) { index, evidence in
                        HStack(alignment: .top, spacing: PQSpacing.md) {
                            EvidencePhotoThumbnail(
                                path: session.evidencePhotoPaths[evidence.id],
                                fallbackSymbol: evidence.symbol
                            )

                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(index + 1). \(evidence.title)")
                                    .font(.headline)
                                    .foregroundStyle(PQColor.ink)
                                Text(
                                    session.evidenceObservation(for: evidence.id)
                                        ?? "尚未写下观察"
                                )
                                    .font(.subheadline)
                                    .foregroundStyle(PQColor.mutedInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(PQColor.moss)
                        }
                        .paperCard(padding: 14)
                    }
                }

                Button(evidenceReviewActionTitle) {
                    performStageTransition { $0.beginReasoning() }
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(!isEvidenceReviewReady)
                .opacity(isEvidenceReviewReady ? 1 : 0.48)
            }
        }
    }

    @ViewBuilder
    private var templateWorkbench: some View {
        switch quest.template {
        case .identityAndDamage:
            HostPlantIdentificationWorkbench(
                plants: quest.hostCandidateIDs.compactMap { plantID in
                    SampleContent.plants.first { $0.id == plantID }
                },
                selectedPlantID: session.selectedHostPlantID,
                excludedPlantIDs: session.excludedHostPlantIDs ?? [],
                recommendedPlantID: quest.recommendedHostPlantID,
                isCompleted: session.isTemplateWorkbenchCompleted,
                onSelect: { plantID in
                    session.selectHostPlant(plantID)
                },
                onToggleExclusion: { plantID in
                    session.toggleHostPlantExclusion(plantID)
                },
                onComplete: {
                    guard session.isHostIdentificationReady(
                        candidateIDs: quest.hostCandidateIDs
                    ) else { return }
                    session.completeTemplateWorkbench()
                }
            )
        case .seasonalRevisit:
            SeasonalRevisitWorkbench(
                currentPhotoPath: currentComparisonPhotoPath,
                reviewedKeys: session.reviewedComparisonKeys,
                opacity: session.comparisonOpacity,
                changeFinding: session.seasonalChangeFinding,
                isCompleted: session.isTemplateWorkbenchCompleted,
                onToggle: { key in
                    session.toggleComparisonReview(key)
                },
                onOpacityChange: { opacity in
                    session.updateComparisonOpacity(opacity)
                },
                onSelectChange: { finding in
                    session.selectSeasonalChange(finding)
                },
                onComplete: {
                    session.completeTemplateWorkbench()
                }
            )
        case .lookalikeComparison:
            LookalikeComparisonWorkbench(
                evidence: quest.evidence,
                reviewedKeys: session.reviewedComparisonKeys,
                findings: session.traitComparisonFindings ?? [:],
                isCompleted: session.isTemplateWorkbenchCompleted,
                onSelectFinding: { evidenceID, finding in
                    session.recordTraitComparison(
                        finding,
                        for: evidenceID
                    )
                },
                onComplete: {
                    session.completeTemplateWorkbench()
                }
            )
        }
    }

    private var currentComparisonPhotoPath: String? {
        quest.evidence.lazy.compactMap {
            session.evidencePhotoPaths[$0.id]
        }.first
    }

    private var isEvidenceReviewReady: Bool {
        session.isTemplateWorkbenchCompleted
    }

    private var evidenceReviewActionTitle: String {
        if isEvidenceReviewReady {
            return "开始推理"
        }
        switch quest.template {
        case .identityAndDamage:
            return "先完成受害植物判断"
        case .seasonalRevisit:
            return "先完成季节叠层"
        case .lookalikeComparison:
            return "先完成四项对照"
        }
    }

    private var reasoning: some View {
        QuestPageContainer(
            onBack: returnToPreviousStage,
            onClose: { showExitConfirmation = true }
        ) {
            VStack(alignment: .leading, spacing: PQSpacing.lg) {
                VStack(alignment: .leading, spacing: PQSpacing.xs) {
                    SectionEyebrow(text: "建立假设")
                    Text(quest.reasoningPrompt)
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text("先选一个候选对象，再用现场证据检验它：证据可能让它更符合、不符合，或暂时不能确定。")
                        .font(.subheadline)
                        .foregroundStyle(PQColor.mutedInk)
                }

                ReasoningStepsStrip()

                EvidenceRelationLegend()

                LazyVGrid(columns: reasoningColumns, spacing: PQSpacing.sm) {
                    ForEach(quest.suspects) { suspect in
                        SuspectCard(
                            suspect: suspect,
                            isSelected: session.selectedSuspectID == suspect.id,
                            disposition: session.disposition(for: suspect.id),
                            assessedCount: session.assessedEvidenceCount(
                                for: suspect.id,
                                evidenceIDs: quest.evidence.map(\.id)
                            ),
                            evidenceCount: quest.evidence.count
                        ) {
                            session.selectSuspect(suspect)
                            HapticFeedback.selection()
                        }
                    }
                }

                if let selectedSuspect {
                    VStack(alignment: .leading, spacing: PQSpacing.md) {
                        VStack(alignment: .leading, spacing: 5) {
                            SectionEyebrow(text: "当前检验")
                            Text(selectedSuspect.name)
                                .font(.title2.bold())
                                .foregroundStyle(PQColor.ink)
                            Text("逐条回答：这项观察是否符合它通常留下的痕迹？")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        CandidateReferenceCard(
                            suspect: selectedSuspect,
                            comparisonQuestion: ReasoningKnowledgePolicy.comparisonQuestion(
                                for: selectedSuspect
                            )
                        )

                        ForEach(quest.evidence) { evidence in
                            EvidenceAssessmentCard(
                                evidence: evidence,
                                suspectName: selectedSuspect.name,
                                observation: session.evidenceObservation(for: evidence.id),
                                selection: session.assessment(
                                    evidenceID: evidence.id,
                                    suspectID: selectedSuspect.id
                                ),
                                feedback: assessmentFeedback(
                                    for: evidence,
                                    suspect: selectedSuspect
                                )
                            ) { relation in
                                session.assess(
                                    evidenceID: evidence.id,
                                    suspectID: selectedSuspect.id,
                                    as: relation
                                )
                                HapticFeedback.selection()
                            }
                        }

                        if selectedAssessmentCount == quest.evidence.count {
                            ReasoningDecisionPanel(
                                suspect: selectedSuspect,
                                relations: selectedEvidenceRelations,
                                disposition: session.disposition(for: selectedSuspect.id)
                            ) { disposition in
                                session.setDisposition(disposition, for: selectedSuspect.id)
                                HapticFeedback.hypothesisChanged()
                                UIAccessibility.post(
                                    notification: .announcement,
                                    argument: "\(selectedSuspect.name)：\(disposition.title)"
                                )
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }

                Button(submitReasoningTitle) {
                    performStageTransition { $0.conclude() }
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(!isReasoningReady)
                .opacity(isReasoningReady ? 1 : 0.48)
            }
        }
    }

    private var spatialConclusion: some View {
        SpatialConclusionView(
            evidence: conclusionEvidenceForPresentation,
            conclusion: conclusionTitle,
            usesLiveAR: investigationMode == .augmentedReality
                && ARInvestigationView.isSupported,
            onBack: returnToPreviousStage,
            onClose: { showExitConfirmation = true },
            onContinue: {
                performStageTransition { $0.finishSpatialConclusion() }
            }
        )
    }

    private var conclusionEvidenceForPresentation: [ConclusionEvidence] {
        let observations = quest.evidence.compactMap {
            session.evidenceObservation(for: $0.id)
        }
        guard observations.count == quest.conclusionEvidence.count else {
            return quest.conclusionEvidence
        }
        return zip(observations, quest.conclusionEvidence).map { observation, authoredEvidence in
            ConclusionEvidence(
                text: observation,
                isSupporting: authoredEvidence.isSupporting
            )
        }
    }

    private var conclusionDossier: some View {
        QuestPageContainer(
            onBack: returnToPreviousStage,
            onClose: { showExitConfirmation = true }
        ) {
            VStack(alignment: .leading, spacing: PQSpacing.lg) {
                ZStack {
                    RoundedRectangle(cornerRadius: 30)
                        .fill(
                            LinearGradient(
                                colors: [PQColor.forestSolid, PQColor.mossSolid],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    BotanicalMark(size: 190, color: .white)
                        .offset(x: 110, y: 40)

                    VStack(alignment: .leading, spacing: PQSpacing.sm) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(PQColor.sunlight)
                        Text("调查完成")
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(.white)
                        Text("最可能原因")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.68))
                        Text(conclusionTitle)
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                        if let selectedHostPlant {
                            Label(
                                "受害植物：\(selectedHostPlant.name)",
                                systemImage: "leaf.fill"
                            )
                            .font(.caption.bold())
                            .foregroundStyle(.white.opacity(0.78))
                        }
                        Text(
                            session.selectedSuspectID == quest.recommendedSuspectID
                                ? "判断可信度：\(quest.confidence)"
                                : "判断可信度：待补充证据"
                        )
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.82))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PQSpacing.lg)
                }
                .frame(height: 290)

                VStack(alignment: .leading, spacing: PQSpacing.md) {
                    Text("证据链回放")
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)

                    ConclusionEvidenceAssembly(
                        evidence: quest.conclusionEvidence,
                        conclusion: conclusionTitle,
                        reduceMotion: reduceMotion
                    )
                }
                .paperCard()

                VStack(alignment: .leading, spacing: 13) {
                    VStack(alignment: .leading, spacing: 4) {
                        SectionEyebrow(text: "过程收获")
                        Text("这次学会了什么")
                            .font(.title3.bold())
                            .foregroundStyle(PQColor.ink)
                        Text("手账保存的不只有结论，也保存你以后还能再次使用的观察方法。")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }

                    if let selectedHostPlant {
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("认识了\(selectedHostPlant.name)")
                                    .font(.subheadline.bold())
                                Text(plantLearningSummary(for: selectedHostPlant))
                                    .font(.caption)
                                    .foregroundStyle(PQColor.mutedInk)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        } icon: {
                            Image(systemName: "leaf.fill")
                                .foregroundStyle(PQColor.moss)
                        }
                    }

                    Label {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("完成了一次完整推理")
                                .font(.subheadline.bold())
                            Text(inquiryMethodSummary)
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } icon: {
                        Image(systemName: "arrow.triangle.branch")
                            .foregroundStyle(PQColor.terracotta)
                    }

                    InquiryProcessStrip(
                        currentStep: 3,
                        labels: ["观察", "描述", "比较", "解释"]
                    )
                }
                .paperCard()

                Text("科学调查允许保留不确定性。一次观察得出的是“当前最合理的解释”，而不是永远不变的答案。")
                    .font(.footnote)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineSpacing(3)

                Button("收入探植手账") {
                    let wasUnlocked = appState.isUnlocked(completionAchievement)
                    performStageTransition { $0.complete() }
                    onQuestCompleted(session)
                    appState.clearActiveSession(for: quest.id)
                    unlockedAchievementDuringCompletion =
                        !wasUnlocked && appState.isUnlocked(completionAchievement)
                    HapticFeedback.investigationCompleted()
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }
        }
    }

    private var completion: some View {
        ZStack {
            PaperBackground()

            VStack(spacing: PQSpacing.lg) {
                AchievementMedallion(
                    achievement: completionAchievement,
                    isUnlocked: appState.isUnlocked(completionAchievement),
                    size: 150
                )

                VStack(spacing: 8) {
                    Text(
                        unlockedAchievementDuringCompletion
                            ? "新徽章已解锁"
                            : "调查档案已归档"
                    )
                        .font(.system(.largeTitle, design: .serif, weight: .bold))
                        .foregroundStyle(PQColor.ink)
                    Text(
                        appState.isUnlocked(completionAchievement)
                            ? completionAchievement.title
                            : quest.title
                    )
                        .font(.title2.bold())
                        .foregroundStyle(completionAchievement.accent)
                    Text(completionMessage)
                        .font(.body)
                        .foregroundStyle(PQColor.mutedInk)
                        .multilineTextAlignment(.center)
                }

                Label(
                    "经验与植物档案已更新 · LV.\(appState.investigatorProgress.level)",
                    systemImage: "sparkles"
                )
                    .font(.headline)
                    .foregroundStyle(PQColor.terracotta)
                    .padding(.horizontal, PQSpacing.md)
                    .padding(.vertical, 12)
                    .background(PQColor.terracotta.opacity(0.1), in: Capsule())

                Button("返回调查局") {
                    dismiss()
                }
                .buttonStyle(PrimaryActionButtonStyle())
            }
            .padding(PQSpacing.lg)
        }
    }

    private var conclusionTitle: String {
        quest.suspects.first(where: { $0.id == session.selectedSuspectID })?.name ?? "仍需调查"
    }

    private func plantLearningSummary(for plant: PlantProfile) -> String {
        let recorded = [
            PlantRecognitionTrait.leafShape,
            .leafMargin,
            .leafArrangement,
            .leafVein
        ].compactMap { trait -> String? in
            guard let value = session.plantObservation(for: trait) else { return nil }
            return "\(trait.title)是\(value)"
        }

        if recorded.isEmpty {
            return "\(plant.summary) 下次观察时记得：\(plant.observationTip)"
        }
        return recorded.joined(separator: "，") + "。下次再认：\(plant.observationTip)"
    }

    private var inquiryMethodSummary: String {
        switch quest.template {
        case .identityAndDamage:
            "先区分植物天生叶缘与后来损伤，再把痕迹、活动位置和环境条件交叉验证。"
        case .seasonalRevisit:
            "先描述芽鳞和芽的位置，再用同种、不同朝向的植物做控制变量比较。"
        case .lookalikeComparison:
            "不靠颜色猜名称，而是逐项比较叶序、叶缘、叶脉和质感，再排除不吻合的候选。"
        }
    }

    @ViewBuilder
    private var briefingFacts: some View {
        BriefingFact(symbol: "clock", title: "\(quest.duration) 分钟", caption: "预计用时")
        BriefingFact(symbol: "location", title: quest.location, caption: "调查地点")
        BriefingFact(
            symbol: "camera",
            title: "\(quest.evidence.count) 项",
            caption: "观察证据"
        )
    }

    private var selectedSuspect: Suspect? {
        quest.suspects.first(where: { $0.id == session.selectedSuspectID })
    }

    private var selectedHostPlant: PlantProfile? {
        guard let plantID = session.selectedHostPlantID else { return nil }
        return SampleContent.plants.first { $0.id == plantID }
    }

    private var reasoningColumns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return [GridItem(.flexible())]
        }
        return [GridItem(.flexible()), GridItem(.flexible())]
    }

    private var selectedAssessmentCount: Int {
        guard let suspectID = session.selectedSuspectID else { return 0 }
        return session.assessedEvidenceCount(
            for: suspectID,
            evidenceIDs: quest.evidence.map(\.id)
        )
    }

    private var selectedEvidenceRelations: [EvidenceRelation] {
        guard let suspectID = session.selectedSuspectID else { return [] }
        return quest.evidence.compactMap {
            session.assessment(evidenceID: $0.id, suspectID: suspectID)
        }
    }

    private var isReasoningReady: Bool {
        guard let suspectID = session.selectedSuspectID else { return false }
        return session.disposition(for: suspectID) == .retained
            && selectedAssessmentCount == quest.evidence.count
    }

    private var submitReasoningTitle: String {
        guard let suspectID = session.selectedSuspectID else {
            return "先选择一个嫌疑对象"
        }
        if session.disposition(for: suspectID) != .retained {
            return selectedAssessmentCount == quest.evidence.count
                ? "先决定是否保留这个候选"
                : "继续检验证据"
        }
        let remaining = quest.evidence.count - selectedAssessmentCount
        return remaining == 0 ? "提交证据链" : "还需判断 \(remaining) 条证据"
    }

    private func assessmentFeedback(
        for evidence: Evidence,
        suspect: Suspect
    ) -> String? {
        guard
            let selection = session.assessment(
                evidenceID: evidence.id,
                suspectID: suspect.id
            )
        else {
            return nil
        }

        guard let inference = quest.inferences.first(where: {
                $0.evidenceID == evidence.id && $0.suspectID == suspect.id
            })
            ?? ReasoningKnowledgePolicy.inference(for: evidence, suspect: suspect)
        else {
            return observationSummary(for: evidence)
                + "你的标记已保存。参考“\(suspect.subtitle)”继续比较；如果这条观察区分力不够，选择“不能确定”同样合理。"
        }

        if selection == inference.expectedRelation {
            return observationSummary(for: evidence) + "参考知识：\(inference.feedback)"
        }

        return observationSummary(for: evidence)
            + "你的标记已保留。再读这条参考知识后，可以修改，也可以带着理由继续保留：\(inference.feedback)"
    }

    private func observationSummary(for evidence: Evidence) -> String {
        guard let observation = session.evidenceObservation(for: evidence.id) else {
            return "你还没有为这条证据写下观察。"
        }
        return "你记录为“\(observation)”。"
    }

    private var completionAchievement: Achievement {
        AchievementCatalog.all.first(where: { $0.id == quest.completionAchievementID })
            ?? AchievementCatalog.all[0]
    }

    private var completionMessage: String {
        switch quest.template {
        case .identityAndDamage:
            "你完成了一条有证据链的损伤调查，结论已收入手账。"
        case .seasonalRevisit:
            "你用同种对照解释了萌芽差异，这次季节观察已收入手账。"
        case .lookalikeComparison:
            "你通过叶序、叶缘与叶脉完成了身份排除，记录已收入手账。"
        }
    }

    private var cameraAccessMessage: String {
        switch cameraAccessIssue {
        case .denied:
            "相机权限已关闭。你可以前往系统设置开启，或使用预置现场完成全部观察与推理。"
        case .restricted:
            "此设备限制了相机访问。预置现场仍保留完整的观察、比较与推理流程。"
        case .unavailable:
            "当前设备没有可用相机。预置现场仍可离线完成整个案件。"
        case .authorized, .notDetermined, .none:
            "你仍然可以使用预置现场完成全部观察与推理。"
        }
    }

    private func prepareCameraEntry(_ mode: InvestigationMode) {
        let status = CameraPermission.status
        switch CameraEntryPolicy.decision(for: status) {
        case .begin:
            beginPlantRecognition(mode)
        case .explainBeforeRequest:
            pendingCameraMode = mode
        case .offerFallback:
            cameraAccessIssue = status
        }
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            return
        }
        UIApplication.shared.open(url)
    }

    private func requestCameraAndBegin(_ mode: InvestigationMode) {
        Task {
            let status = await CameraPermission.requestAccess()
            guard status == .authorized else {
                cameraAccessIssue = status
                return
            }
            arTrackingIssue = nil
            beginPlantRecognition(mode)
        }
    }

    private func beginPlantRecognition(_ mode: InvestigationMode) {
        let modeChanged = investigationMode != mode
        investigationMode = mode
        isVirtualMagnifierEnabled = false
        arPlacedEvidenceIndex = nil
        selectedObservationLens = nil
        arClueGuidance = .finding
        arTrackingIssue = nil
        if modeChanged || session.stage != .plantRecognition {
            isARAreaLocked = false
            arResetToken += 1
        }
        performStageTransition { $0.enterPlantRecognition(mode: mode) }
    }

    private func beginPresetPlantRecognition(useAR: Bool) {
        session.usesPresetMedia = true
        if useAR, ARInvestigationView.isSupported {
            prepareCameraEntry(.augmentedReality)
        } else {
            beginPlantRecognition(.demo)
        }
    }

    private func beginInvestigation(_ mode: InvestigationMode) {
        let modeChanged = investigationMode != mode
        investigationMode = mode
        isVirtualMagnifierEnabled = false
        arPlacedEvidenceIndex = nil
        selectedObservationLens = nil
        arClueGuidance = .finding
        arTrackingIssue = nil
        if modeChanged {
            isARAreaLocked = false
            arResetToken += 1
        }
        performStageTransition { $0.enterInvestigation(mode: mode) }
    }

    private var recognitionPlants: [PlantProfile] {
        let ids = quest.hostCandidateIDs.isEmpty
            ? quest.plantIDs
            : quest.hostCandidateIDs
        return ids.compactMap { id in
            SampleContent.plants.first { $0.id == id }
        }
    }

    private var plantPhotoIsReady: Bool {
        investigationMode == .demo
            || session.plantRecognitionPhotoPath != nil
            || (
                session.usesPresetMedia
                    && investigationMode == .augmentedReality
                    && isARAreaLocked
            )
    }

    private func capturePlantPhoto() {
        guard !isPlantCapturing else { return }
        isPlantCapturing = true
        plantCaptureRequestToken += 1
    }

    private func reviewPlantPhoto(_ image: UIImage) {
        isPlantCapturing = false
        do {
            let path = try EvidencePhotoStore.save(
                image,
                questID: quest.id,
                evidenceID: "plant-recognition"
            )
            pendingPlantPhotoPath = path
            let quality = EvidencePhotoQualityAnalyzer.analyze(image)
            if quality.isGoodEnough {
                plantPhotoWasAccepted()
            } else {
                plantCaptureError = quality.issues
                    .map { $0.guidance }
                    .joined(separator: "\n")
            }
        } catch {
            plantCaptureError = "照片无法写入本地手账：\(error.localizedDescription)"
        }
    }

    private func plantPhotoWasAccepted() {
        guard let pendingPlantPhotoPath else { return }
        session.plantRecognitionPhotoPath = pendingPlantPhotoPath
        self.pendingPlantPhotoPath = nil
        isPlantCapturing = false
    }

    private func finishPlantRecognition() {
        guard session.isPlantRecognitionReady() else { return }
        isARAreaLocked = false
        arResetToken += 1
        performStageTransition { $0.finishPlantRecognition() }
    }

    private func returnToPreviousStage() {
        guard let previousSession else { return }
        let direction = QuestFlowTransitionPolicy.direction(
            from: session.stage,
            to: previousSession.stage
        )
        prepareStageOverlay(
            target: previousSession.stage,
            direction: direction
        )
        applyReturnedSession(previousSession)
        animatePreparedStageOverlay(
            to: previousSession.stage,
            completesTransition: true
        )
    }

    private func applyReturnedSession(_ previousSession: QuestSession) {
        let departingStage = session.stage
        session = previousSession

        isCapturing = false
        pendingEvidenceCollection = nil
        deferredTraceCollection = nil
        deferredReviewCollection = nil
        captureError = nil
        arTrackingIssue = nil
        arClueGuidance = .finding

        if departingStage == .investigating || session.stage == .investigating {
            isARAreaLocked = false
            arResetToken += 1
        }

        HapticFeedback.selection()
    }

    private func performStageTransition(
        _ update: (inout QuestSession) -> Void
    ) {
        let previousStage = session.stage
        var updatedSession = session
        update(&updatedSession)

        guard previousStage != updatedSession.stage else {
            session = updatedSession
            return
        }

        let direction = QuestFlowTransitionPolicy.direction(
            from: previousStage,
            to: updatedSession.stage
        )
        prepareStageOverlay(
            target: updatedSession.stage,
            direction: direction
        )
        session = updatedSession
        animatePreparedStageOverlay(
            to: updatedSession.stage,
            completesTransition: true
        )
    }

    private func prepareStageOverlay(
        target: QuestStage,
        direction: QuestFlowTransitionDirection,
        initialProgress: CGFloat = 0
    ) {
        transitionTask?.cancel()
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            transitionDirection = direction
            transitionTargetStage = target
            transitionProgress = min(max(initialProgress, 0), 1)
        }
    }

    private func animatePreparedStageOverlay(
        to target: QuestStage,
        completesTransition: Bool
    ) {
        let usesFade = transitionUsesFade(to: target)
        let animation: Animation
        let duration: Duration

        if reduceMotion {
            animation = .easeOut(duration: 0.20)
            duration = .milliseconds(220)
        } else if usesFade {
            animation = .easeInOut(duration: 0.30)
            duration = .milliseconds(330)
        } else {
            animation = PQMotion.page
            duration = .milliseconds(540)
        }

        transitionTask?.cancel()
        transitionTask = Task { @MainActor in
            await Task.yield()
            guard !Task.isCancelled else { return }

            withAnimation(animation) {
                transitionProgress = completesTransition ? 1 : 0
            }

            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }

            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if completesTransition {
                    displayedStage = target
                }
                transitionTargetStage = nil
                transitionProgress = 0
            }
        }
    }

    private func discardChangesAndExit() {
        persistenceTask?.cancel()
        shouldPersistOnDisappear = false
        if let sessionBeforeEntry {
            appState.saveActiveSession(sessionBeforeEntry)
        } else {
            appState.clearActiveSession(for: quest.id)
        }
        shouldDismissAfterExitSheet = true
        showExitConfirmation = false
    }

    private func finishPendingQuestDismissal() {
        guard shouldDismissAfterExitSheet else { return }
        shouldDismissAfterExitSheet = false
        dismiss()
    }

    private func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .active:
            guard session.stage == .investigating else { return }
            AudioFeedback.startAmbientNature()
            if investigationMode == .augmentedReality,
               arTrackingIssue == .interrupted
            {
                arTrackingIssue = .relocalizing
            }
            if wasCaptureInterrupted {
                wasCaptureInterrupted = false
                captureError = "拍摄被系统中断。镜头已恢复，请重新拍摄，或先记录这条观察。"
            }

        case .inactive, .background:
            AudioFeedback.stopAmbientNature()
            if session.stage != .completed {
                appState.saveActiveSession(session)
            }

            let response = InvestigationLifecyclePolicy.interruptionResponse(
                stage: session.stage,
                mode: investigationMode,
                isCapturing: isCapturing,
                isCommittingEvidence: pendingEvidenceCollection != nil
            )
            if response.shouldCancelCapture {
                isCapturing = false
                wasCaptureInterrupted = true
            }
            if let trackingIssue = response.trackingIssue {
                arTrackingIssue = trackingIssue
            }

        @unknown default:
            break
        }
    }

    private func reviewCapturedImage(_ image: UIImage, for evidence: Evidence) {
        AudioFeedback.play(.cameraShutter)
        isCapturing = false
        let quality = EvidencePhotoQualityAnalyzer.analyze(image)
        pendingPhotoReview = PendingPhotoReview(
            image: image,
            evidenceID: evidence.id,
            quality: quality
        )
    }

    private func demoEvidenceAssetName(for evidence: Evidence) -> String? {
        guard quest.id == SampleContent.flagshipQuest.id else { return nil }
        return switch evidence.id {
        case "edge": "DemoEvidenceEdge"
        case "underside": "DemoEvidenceUnderside"
        case "ground": "DemoEvidenceGround"
        case "control": "DemoEvidenceControl"
        default: nil
        }
    }

    private func persistCapturedImage(_ image: UIImage, for evidence: Evidence) {
        do {
            let path = try EvidencePhotoStore.save(
                image,
                questID: quest.id,
                evidenceID: evidence.id
            )
            isCapturing = false
            if quest.id == SampleContent.flagshipQuest.id {
                if evidence.id == "edge" {
                    presentTraceComparison(for: evidence, photoPath: path)
                } else {
                    presentEvidenceReview(for: evidence, photoPath: path)
                }
            } else {
                beginEvidenceCollection(evidence, photoPath: path)
            }
        } catch {
            isCapturing = false
            captureError = "照片无法写入本地手账：\(error.localizedDescription)"
        }
    }

    private func commitPendingAcceptedPhoto() {
        guard let pendingAcceptedPhoto else { return }
        self.pendingAcceptedPhoto = nil
        guard let evidence = quest.evidence.first(
            where: { $0.id == pendingAcceptedPhoto.evidenceID }
        ) else {
            captureError = "这条证据已更新，请重新拍摄。"
            return
        }
        persistCapturedImage(pendingAcceptedPhoto.image, for: evidence)
    }

    private func presentTraceComparison(
        for evidence: Evidence,
        photoPath: String?
    ) {
        pendingTraceEvidenceID = evidence.id
        pendingTracePhotoPath = photoPath
        showTraceComparison = true
    }

    private func finishTraceComparison(pattern: TracePattern) {
        guard
            let pendingTraceEvidenceID,
            let evidence = quest.evidence.first(where: { $0.id == pendingTraceEvidenceID })
        else { return }

        session.recordEvidenceObservation(
            evidenceID: evidence.id,
            observation: pattern.observationText
        )

        deferredTraceCollection = PendingEvidenceCollection(
            evidence: evidence,
            photoPath: pendingTracePhotoPath
        )
        self.pendingTraceEvidenceID = nil
        pendingTracePhotoPath = nil
    }

    private func beginDeferredTraceCollection() {
        guard let deferredTraceCollection else { return }
        self.deferredTraceCollection = nil
        beginEvidenceCollection(
            deferredTraceCollection.evidence,
            photoPath: deferredTraceCollection.photoPath
        )
    }

    private func presentEvidenceReview(
        for evidence: Evidence,
        photoPath: String?
    ) {
        pendingEvidenceReview = PendingEvidenceReview(
            evidence: evidence,
            photoPath: photoPath
        )
    }

    private func finishEvidenceReview(
        _ review: PendingEvidenceReview,
        choice: EvidenceReviewChoice
    ) {
        session.recordEvidenceObservation(
            evidenceID: review.evidence.id,
            observation: choice.title
        )
        deferredReviewCollection = PendingEvidenceCollection(
            evidence: review.evidence,
            photoPath: review.photoPath
        )
    }

    private func beginDeferredEvidenceReview() {
        guard let deferredReviewCollection else { return }
        self.deferredReviewCollection = nil
        beginEvidenceCollection(
            deferredReviewCollection.evidence,
            photoPath: deferredReviewCollection.photoPath
        )
    }

    private func beginEvidenceCollection(
        _ evidence: Evidence,
        photoPath: String?
    ) {
        guard
            session.stage == .investigating,
            pendingEvidenceCollection == nil
        else { return }

        isCapturing = true
        pendingEvidenceCollection = PendingEvidenceCollection(
            evidence: evidence,
            photoPath: photoPath
        )
        HapticFeedback.evidenceFound()
        UIAccessibility.post(
            notification: .announcement,
            argument: "已发现\(evidence.title)，正在收入证据袋"
        )
    }

    private func completeEvidenceCollection(id: UUID) {
        guard
            let pendingEvidenceCollection,
            pendingEvidenceCollection.id == id,
            session.stage == .investigating
        else { return }

        self.pendingEvidenceCollection = nil
        isCapturing = false
        isVirtualMagnifierEnabled = false
        arPlacedEvidenceIndex = nil
        selectedObservationLens = nil
        performStageTransition {
            $0.collect(
                pendingEvidenceCollection.evidence,
                photoPath: pendingEvidenceCollection.photoPath,
                totalEvidence: quest.evidence.count
            )
        }
    }
}

private struct FieldObservationGuideStrip: View {
    let guide: FieldObservationGuide

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            guideRow(number: "1", title: "找位置", text: guide.focus)
            guideRow(number: "2", title: "说特征", text: guide.describe)
            guideRow(number: "3", title: "先别下结论", text: guide.boundary)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PQColor.sprout.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
    }

    private func guideRow(number: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(number)
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(PQColor.forest, in: Circle())
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(PQColor.ink)
                .frame(width: 68, alignment: .leading)
            Text(text)
                .font(.caption2)
                .foregroundStyle(PQColor.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

private struct FieldEntryRole: View {
    let title: String
    let detail: String
    let symbol: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.caption.bold())
                .foregroundStyle(PQColor.forest)
                .frame(width: 30, height: 30)
                .background(PQColor.leafAccent.opacity(0.24), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2.bold())
                    .foregroundStyle(PQColor.ink)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.78)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .padding(.horizontal, 9)
        .background(PQColor.sageSurface.opacity(0.54), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct ARFieldMissionCard: View {
    let mission: EvidenceFieldMission
    let isPinPlaced: Bool
    let selectedLens: ObservationLens?
    let onSelectLens: (ObservationLens) -> Void

    private var hasMatchedLens: Bool {
        selectedLens == mission.recommendedLens
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: isPinPlaced ? "mappin.and.ellipse.circle.fill" : "hand.tap.fill")
                    .font(.title3.bold())
                    .foregroundStyle(isPinPlaced ? PQColor.forest : PQColor.terracotta)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(isPinPlaced ? "\(mission.markerTitle)已落下" : "点按真实线索，放下\(mission.markerTitle)")
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(
                        isPinPlaced
                            ? "位置不准时，直接点按新的位置移动它。"
                            : mission.focusPrompt
                    )
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if isPinPlaced {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("选择观察镜片")
                            .font(.caption2.bold())
                            .foregroundStyle(PQColor.mutedInk)
                        Spacer()
                        Text("先决定怎么看，再记录")
                            .font(.caption2)
                            .foregroundStyle(PQColor.terracotta)
                    }

                    HStack(spacing: 7) {
                        ForEach(ObservationLens.allCases) { lens in
                            Button {
                                onSelectLens(lens)
                            } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: lens.symbol)
                                        .font(.caption.bold())
                                    Text(lens.title)
                                        .font(.caption2.bold())
                                }
                                .frame(maxWidth: .infinity, minHeight: 46)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(
                                selectedLens == lens ? .white : PQColor.forest
                            )
                            .background(
                                selectedLens == lens
                                    ? PQColor.forestSolid
                                    : PQColor.paper.opacity(0.64),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(
                                        selectedLens == lens
                                            ? Color.clear
                                            : PQColor.forest.opacity(0.12),
                                        lineWidth: 1
                                    )
                            }
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let selectedLens, isPinPlaced {
                HStack(alignment: .top, spacing: 8) {
                    Image(
                        systemName: hasMatchedLens
                            ? "lightbulb.fill"
                            : "arrow.triangle.branch"
                    )
                    .foregroundStyle(hasMatchedLens ? PQColor.sunlight : PQColor.terracotta)

                    Text(
                        hasMatchedLens
                            ? mission.knowledgeReveal
                            : "“\(selectedLens.title)”适合\(selectedLens.purpose)，但这条线索更需要从“\(mission.recommendedLens.title)”入手。"
                    )
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isPinPlaced ? PQColor.sageSurface.opacity(0.68) : PQColor.leafAccent.opacity(0.14),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(
                    hasMatchedLens
                        ? PQColor.moss.opacity(0.32)
                        : PQColor.forest.opacity(0.10),
                    lineWidth: 1
                )
        }
    }
}

private struct InvestigationExitSheet: View {
    let quest: Quest
    let session: QuestSession
    let onSaveAndExit: () -> Void
    let onExitWithoutSaving: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var collectedCount: Int {
        session.collectedEvidenceIDs.count
    }

    private var progress: Double {
        Double(collectedCount) / Double(max(quest.evidence.count, 1))
    }

    private var resumeText: String {
        switch session.stage {
        case .briefing:
            return "返回后继续查看案件档案。"
        case .locating:
            return "返回后继续选择现场和调查方式。"
        case .plantRecognition:
            return "返回后继续认识目标植物，已经记录的观察不会丢失。"
        case .investigating:
            guard session.evidenceIndex < quest.evidence.count else {
                return "返回后继续整理现场证据。"
            }
            return "返回后继续观察「\(quest.evidence[session.evidenceIndex].title)」。"
        case .reviewingEvidence:
            return "返回后继续复核证据和对照记录。"
        case .reasoning:
            return "返回后继续整理证据链，已经做过的判断不会丢失。"
        case .spatialConclusion:
            return "返回后继续生成空间证据链。"
        case .conclusion:
            return "返回后继续归档调查结论。"
        case .completed:
            return "案件已经归档到探植手账。"
        }
    }

    var body: some View {
        ZStack {
            if reduceTransparency {
                PQColor.fieldPaper
            } else {
                PaperTextureSurface(baseColor: PQColor.fieldPaper)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: "archivebox.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(
                                PQColor.forestSolid,
                                in: RoundedRectangle(cornerRadius: 17)
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            Text(quest.caseNumber)
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(PQColor.terracotta)
                            Text("先把现场记录收好")
                                .font(.system(.title2, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("调查进度")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(collectedCount) / \(quest.evidence.count) 条证据")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(PQColor.forest)
                        }
                        .foregroundStyle(PQColor.ink)

                        ProgressView(value: progress)
                            .tint(PQColor.terracotta)

                        Text(resumeText)
                            .font(.subheadline)
                            .foregroundStyle(PQColor.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .background(
                        PQColor.sprout.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 18)
                    )

                    Button("继续调查", action: onContinue)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(PQColor.forest)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            PQColor.sprout.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 15)
                        )

                    Button("保存并离开", action: onSaveAndExit)
                        .buttonStyle(PrimaryActionButtonStyle())

                    Button(
                        "离开但不保存",
                        role: .destructive,
                        action: onExitWithoutSaving
                    )
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(
                        Color.red.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 14)
                    )

                    Label(
                        "照片、证据和推理只保存在这台设备",
                        systemImage: "lock.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 22)
                .padding(.vertical, 20)
            }
        }
    }
}

private struct EvidenceCollectionOverlay: View {
    let evidence: Evidence
    let mission: EvidenceFieldMission
    let collectedNumber: Int
    let total: Int
    let onComplete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLaunched = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(reduceTransparency ? 0.10 : 0.04)
                    .ignoresSafeArea()

                evidenceBag
                    .position(x: proxy.size.width / 2, y: 112)
                    .opacity(reduceMotion || isLaunched ? 1 : 0)
                    .scaleEffect(reduceMotion || isLaunched ? 1 : 0.76)

                evidenceCard
                    .position(
                        x: proxy.size.width / 2,
                        y: reduceMotion || !isLaunched
                            ? proxy.size.height * 0.55
                            : 112
                    )
                    .scaleEffect(reduceMotion || !isLaunched ? 1 : 0.24)
                    .opacity(isLaunched ? (reduceMotion ? 0 : 0.08) : 1)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已发现\(evidence.title)，\(mission.knowledgeReveal)，正在收入证据袋")
        .task {
            await animateCollection()
        }
    }

    private var evidenceCard: some View {
        HStack(spacing: 13) {
            Image(systemName: evidence.symbol)
                .font(.title2)
                .foregroundStyle(PQColor.forest)
                .frame(width: 48, height: 48)
                .background(PQColor.sprout.opacity(0.30), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(mission.actTitle)
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.terracotta)
                Text(evidence.title)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(mission.knowledgeReveal)
                    .font(.caption2)
                    .foregroundStyle(PQColor.mutedInk)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Image(systemName: "checkmark.seal.fill")
                .foregroundStyle(PQColor.moss)
        }
        .padding(14)
        .background(PQColor.parchment, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(PQColor.forest.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: PQColor.ink.opacity(0.18), radius: 18, y: 10)
        .padding(.horizontal, 34)
    }

    private var evidenceBag: some View {
        HStack(spacing: 8) {
            Image(systemName: "archivebox.fill")
            Text("证据袋 \(collectedNumber)/\(total)")
                .font(.caption.bold())
        }
        .foregroundStyle(PQColor.ink)
        .padding(.horizontal, 13)
        .frame(minHeight: 44)
        .background(PQColor.sunlight, in: Capsule())
        .overlay {
            Capsule()
                .stroke(.white.opacity(0.72), lineWidth: 1)
        }
    }

    @MainActor
    private func animateCollection() async {
        await Task.yield()
        guard !Task.isCancelled else { return }

        try? await Task.sleep(
            for: reduceMotion ? .milliseconds(850) : .milliseconds(1_050)
        )
        guard !Task.isCancelled else { return }

        withAnimation(
            reduceMotion
                ? .easeOut(duration: 0.18)
                : .smooth(duration: 0.46, extraBounce: 0)
        ) {
            isLaunched = true
        }

        try? await Task.sleep(
            for: reduceMotion ? .milliseconds(220) : .milliseconds(520)
        )
        guard !Task.isCancelled else { return }
        onComplete()
    }
}

private struct PhotoQualityReviewView: View {
    let image: UIImage
    let quality: EvidencePhotoQuality
    let onRetake: () -> Void
    let onUsePhoto: (UIImage) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var obscuresSurroundings = false
    @State private var protectedImage: UIImage?
    @State private var isPreparingProtection = false

    private var displayedImage: UIImage {
        obscuresSurroundings ? protectedImage ?? image : image
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        VStack(alignment: .leading, spacing: PQSpacing.xs) {
                            SectionEyebrow(text: "证据复核")
                            Text("再确认一下照片")
                                .font(.system(.largeTitle, design: .serif, weight: .bold))
                                .foregroundStyle(PQColor.ink)
                            Text("好证据要让别人也能看清你观察到的细节。")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }

                        ZStack {
                            Image(uiImage: displayedImage)
                                .resizable()
                                .scaledToFill()
                                .frame(maxWidth: .infinity)
                                .frame(height: 270)
                                .clipped()

                            if obscuresSurroundings {
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(
                                        .white.opacity(0.9),
                                        style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])
                                    )
                                    .padding(.horizontal, 40)
                                    .padding(.vertical, 36)
                                    .transition(.opacity)
                                    .accessibilityHidden(true)
                            }

                            if isPreparingProtection {
                                ProgressView("正在本机保护画面")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background {
                                        if reduceTransparency {
                                            Capsule().fill(PQColor.parchment)
                                        } else {
                                            Capsule().fill(.ultraThinMaterial)
                                        }
                                    }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 26))
                        .overlay(alignment: .topTrailing) {
                            Label(
                                obscuresSurroundings ? "周围已弱化" : "仅在本机分析",
                                systemImage: obscuresSurroundings ? "eye.slash.fill" : "lock.fill"
                            )
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.forest)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(PQColor.parchment, in: Capsule())
                            .padding(12)
                        }
                        .animation(
                            reduceMotion ? .easeOut(duration: 0.15) : PQMotion.reveal,
                            value: obscuresSurroundings
                        )

                        VStack(alignment: .leading, spacing: PQSpacing.sm) {
                            if quality.isGoodEnough {
                                HStack(alignment: .top, spacing: 12) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.title3)
                                        .foregroundStyle(PQColor.forest)
                                        .frame(width: 28)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("细节清晰，可以作为证据")
                                            .font(.headline)
                                            .foregroundStyle(PQColor.ink)
                                        Text("叶缘与明暗层次足够清楚，确认后会收入本机手账。")
                                            .font(.subheadline)
                                            .foregroundStyle(PQColor.mutedInk)
                                    }
                                }
                            } else {
                                ForEach(quality.issues) { issue in
                                    HStack(alignment: .top, spacing: 12) {
                                        Image(systemName: issue.symbol)
                                            .font(.title3)
                                            .foregroundStyle(PQColor.terracotta)
                                            .frame(width: 28)

                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(issue.title)
                                                .font(.headline)
                                                .foregroundStyle(PQColor.ink)
                                            Text(issue.guidance)
                                                .font(.subheadline)
                                                .foregroundStyle(PQColor.mutedInk)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .paperCard()

                        Button {
                            setSurroundingsProtection(!obscuresSurroundings)
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "viewfinder.circle.fill")
                                    .font(.system(size: 30))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(PQColor.forest, PQColor.sprout.opacity(0.72))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("保护周围环境")
                                        .font(.headline)
                                        .foregroundStyle(PQColor.ink)
                                    Text("保留中心植物，柔和弱化路人和标识")
                                        .font(.caption)
                                        .foregroundStyle(PQColor.mutedInk)
                                }

                                Spacer(minLength: 8)

                                Image(
                                    systemName: obscuresSurroundings
                                        ? "checkmark.circle.fill"
                                        : "circle"
                                )
                                .font(.title2)
                                .foregroundStyle(
                                    obscuresSurroundings ? PQColor.forest : PQColor.mutedInk
                                )
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .paperCard()
                        .accessibilityLabel("保护周围环境")
                        .accessibilityValue(obscuresSurroundings ? "已开启" : "已关闭")
                        .accessibilityHint("保留中心植物，模糊照片周围可能出现的路人和标识")

                        VStack(spacing: PQSpacing.sm) {
                            Button {
                                onUsePhoto(displayedImage)
                            } label: {
                                Label("采用这张证据", systemImage: "tray.and.arrow.down.fill")
                            }
                            .buttonStyle(PrimaryActionButtonStyle())
                            .disabled(isPreparingProtection)

                            Button(action: onRetake) {
                                Label("重新拍一张", systemImage: "camera.fill")
                            }
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 48)
                            .buttonStyle(.bordered)
                            .tint(PQColor.forest)
                        }
                    }
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("照片质量")
                        .font(.headline)
                }
            }
        }
        .presentationDetents([.large])
    }

    private func setSurroundingsProtection(_ enabled: Bool) {
        obscuresSurroundings = enabled
        guard enabled, protectedImage == nil, !isPreparingProtection else { return }

        isPreparingProtection = true
        let sourceImage = image
        DispatchQueue.global(qos: .userInitiated).async {
            let result = EvidencePhotoPrivacyProcessor.obscuringSurroundings(in: sourceImage)
            DispatchQueue.main.async {
                protectedImage = result
                isPreparingProtection = false
            }
        }
    }
}

private struct ARRecoveryPanel: View {
    let issue: ARTrackingIssue
    let onRecover: () -> Void
    let onRelocate: () -> Void
    let onUseDemo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: issue.symbol)
                    .font(.title3)
                    .foregroundStyle(PQColor.terracotta)
                    .frame(width: 38, height: 38)
                    .background(PQColor.terracotta.opacity(0.10), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(issue.title)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(issue.message)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
            }

            HStack(spacing: 8) {
                RecoveryActionButton(
                    title: "尝试恢复",
                    symbol: "arrow.clockwise",
                    action: onRecover
                )
                RecoveryActionButton(
                    title: "重新定位",
                    symbol: "scope",
                    action: onRelocate
                )
                RecoveryActionButton(
                    title: "预置现场",
                    symbol: "play.rectangle.fill",
                    action: onUseDemo
                )
            }
        }
        .padding(13)
        .background(PQColor.fieldPaper.opacity(0.96), in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(PQColor.terracotta.opacity(0.20), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct RecoveryActionButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.headline)
                Text(title)
                    .font(.caption2.bold())
                    .lineLimit(1)
            }
            .foregroundStyle(PQColor.forest)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 52)
            .background(PQColor.sprout.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
    }
}

private struct EvidencePhotoThumbnail: View {
    let path: String?
    let fallbackSymbol: String

    var body: some View {
        Group {
            if
                let path,
                let image = UIImage(contentsOfFile: path)
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    PQColor.sprout.opacity(0.22)
                    Image(systemName: fallbackSymbol)
                        .foregroundStyle(PQColor.forest)
                }
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(PQColor.forest.opacity(0.1), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

private struct QuestPageContainer<Content: View>: View {
    let onBack: (() -> Void)?
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content

    init(
        onBack: (() -> Void)? = nil,
        onClose: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.onBack = onBack
        self.onClose = onClose
        self.content = content
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    content()
                        .frame(maxWidth: PQLayout.contentMaxWidth)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, PQLayout.screenPadding)
                        .padding(.top, PQSpacing.sm)
                        .padding(.bottom, PQSpacing.xl + PQSpacing.md)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollIndicators(.hidden)
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let onBack {
                        Button(action: onBack) {
                            Label("返回", systemImage: "chevron.left")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel("返回上一步")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel("离开调查")
                }
            }
        }
    }
}

private struct BriefingFact: View {
    let symbol: String
    let title: String
    let caption: String

    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: symbol)
                .foregroundStyle(PQColor.moss)
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PQColor.ink)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(PQColor.parchment.opacity(0.82), in: RoundedRectangle(cornerRadius: 17))
    }
}

private struct PrivacyNote: View {
    var body: some View {
        HStack(alignment: .top, spacing: PQSpacing.sm) {
            Image(systemName: "hand.raised.fill")
                .foregroundStyle(PQColor.forest)
            VStack(alignment: .leading, spacing: 3) {
                Text("照片只保存在本机")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PQColor.ink)
                Text("相机仅用于记录植物线索，不会自动上传。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(padding: 14)
    }
}

private struct CameraAccessExplanationView: View {
    let mode: InvestigationMode
    let onContinue: () -> Void
    let onUseDemo: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: PQSpacing.lg) {
                    HStack {
                        Spacer()
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(PQColor.parchment, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("关闭")
                    }

                    ZStack {
                        Circle()
                            .fill(PQColor.sprout.opacity(0.48))
                            .frame(width: 88, height: 88)
                        Image(systemName: mode == .augmentedReality ? "arkit" : "camera.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(PQColor.forest)
                    }

                    VStack(alignment: .leading, spacing: PQSpacing.sm) {
                        SectionEyebrow(text: "开始现场观察前")
                        Text("让镜头成为观察工具")
                            .font(.system(.largeTitle, design: .serif, weight: .bold))
                            .foregroundStyle(PQColor.ink)
                        Text(
                            mode == .augmentedReality
                                ? "相机用于把叶缘、叶背和地面线索组织在真实现场中。"
                                : "相机用于对准植物、拍下证据并加入你的调查手账。"
                        )
                        .font(.body)
                        .foregroundStyle(PQColor.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: PQSpacing.sm) {
                        PermissionPromiseRow(
                            symbol: "iphone.gen3",
                            title: "照片只保存在本机"
                        )
                        PermissionPromiseRow(
                            symbol: "icloud.slash.fill",
                            title: "不会自动上传原始照片"
                        )
                        PermissionPromiseRow(
                            symbol: "arrow.uturn.backward.circle.fill",
                            title: "拒绝后仍可使用预置现场"
                        )
                    }
                    .paperCard()

                    VStack(spacing: PQSpacing.sm) {
                        Button(
                            mode == .augmentedReality
                                ? "开始 AR 现场"
                                : "继续使用相机"
                        ) {
                            onContinue()
                        }
                        .buttonStyle(PrimaryActionButtonStyle())

                        Button("使用预置现场") {
                            onUseDemo()
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.plain)
                        .foregroundStyle(PQColor.forest)
                    }
                }
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
                .padding(PQSpacing.md)
                .padding(.bottom, PQSpacing.lg)
            }
        }
    }
}

private struct PermissionPromiseRow: View {
    let symbol: String
    let title: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PQColor.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(title)
    }
}

private struct MapSketch: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Path { path in
                    path.move(to: CGPoint(x: -20, y: proxy.size.height * 0.72))
                    path.addCurve(
                        to: CGPoint(x: proxy.size.width + 20, y: proxy.size.height * 0.25),
                        control1: CGPoint(x: proxy.size.width * 0.28, y: proxy.size.height * 0.52),
                        control2: CGPoint(x: proxy.size.width * 0.72, y: proxy.size.height * 0.48)
                    )
                }
                .stroke(Color.white.opacity(0.72), style: StrokeStyle(lineWidth: 22, lineCap: .round))

                ForEach(0..<7, id: \.self) { index in
                    Image(systemName: "tree.fill")
                        .font(.system(size: 23 + CGFloat(index % 3) * 5))
                        .foregroundStyle(PQColor.moss.opacity(0.72))
                        .position(
                            x: 35 + CGFloat(index) * max((proxy.size.width - 70) / 6, 1),
                            y: index.isMultiple(of: 2) ? 84 : 218
                        )
                }

                ZStack {
                    Circle()
                        .fill(PQColor.terracotta)
                        .frame(width: 46, height: 46)
                        .shadow(color: PQColor.terracotta.opacity(0.3), radius: 10)
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.white)
                }
                .position(x: proxy.size.width * 0.62, y: proxy.size.height * 0.42)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("林荫道预置调查点示意图")
    }
}

private struct PlantRecognitionPhotoPreview: View {
    let photoPath: String?
    let fallbackAssetName: String

    var body: some View {
        Group {
            if
                let photoPath,
                let image = UIImage(contentsOfFile: photoPath)
            {
                Image(uiImage: image)
                    .resizable()
            } else {
                Image(fallbackAssetName)
                    .resizable()
            }
        }
        .scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.72), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 16, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("植物取景照片")
        .accessibilityIdentifier("plantRecognitionPhotoPreview")
    }
}

private struct PlantRecognitionBottomSheetBackground: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(PQColor.fieldPaper.opacity(0.98))
            Rectangle()
                .fill(PQColor.fieldPaper.opacity(0.98))
                .padding(.top, 30)
        }
        .shadow(color: .black.opacity(0.18), radius: 20, y: -6)
        .accessibilityHidden(true)
    }
}

private struct InvestigationPresetBackdrop: View {
    let assetName: String?
    var showsFramedPhoto = true

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.07, green: 0.14, blue: 0.08),
                        Color(red: 0.22, green: 0.38, blue: 0.17),
                        Color(red: 0.48, green: 0.58, blue: 0.29)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let assetName {
                    Image(assetName)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 24)
                        .scaleEffect(1.12)
                        .overlay(Color.black.opacity(0.42))

                    let imageWidth = max(proxy.size.width - 24, 1)
                    let availableHeight = max(proxy.size.height - 340, 180)
                    let imageHeight = min(imageWidth * 0.75, availableHeight)

                    if showsFramedPhoto {
                        Image(assetName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: imageWidth, height: imageHeight)
                            .clipShape(RoundedRectangle(cornerRadius: 24))
                            .overlay {
                                RoundedRectangle(cornerRadius: 24)
                                    .stroke(.white.opacity(0.72), lineWidth: 1)
                            }
                            .shadow(color: .black.opacity(0.28), radius: 18, y: 9)
                            .position(
                                x: proxy.size.width / 2,
                                y: 116 + imageHeight / 2
                            )
                            .accessibilityIdentifier("plantRecognitionPhotoPreview")
                    }
                } else {
                    ForEach(0..<8, id: \.self) { index in
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 74 + CGFloat(index % 3) * 28))
                            .foregroundStyle(
                                .white.opacity(0.08 + Double(index % 2) * 0.05)
                            )
                            .rotationEffect(.degrees(Double(index * 37)))
                            .offset(
                                x: CGFloat((index % 3) - 1) * 115,
                                y: CGFloat(index - 4) * 72
                            )
                    }

                    Color.black.opacity(0.08)
                }

            }
        }
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("已载入的示例证据照片")
    }
}

private struct ARClueGuidancePill: View {
    let state: ARClueGuidanceState

    var body: some View {
        Label(state.title, systemImage: state.symbol)
            .font(.caption.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(backgroundColor, in: Capsule())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("空间线索提示：\(state.title)")
    }

    private var foregroundColor: Color {
        switch state {
        case .ready:
            PQColor.forest
        case .finding, .turnTowardClue:
            PQColor.ink
        case .moveCloser, .stepBack:
            PQColor.terracotta
        }
    }

    private var backgroundColor: Color {
        switch state {
        case .ready:
            PQColor.sprout.opacity(0.22)
        case .finding, .turnTowardClue:
            PQColor.sunlight.opacity(0.24)
        case .moveCloser, .stepBack:
            PQColor.terracotta.opacity(0.12)
        }
    }
}

private struct InvestigationTopBar: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    let current: Int
    let total: Int
    let isLiveAR: Bool
    let onBack: () -> Void
    let onReset: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack {
            HStack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .frame(width: 44, height: 44)
                        .background(.white.opacity(0.10), in: Circle())
                }
                .foregroundStyle(.white)
                .accessibilityLabel("返回现场选择")

                Spacer()

                HStack(spacing: 8) {
                    if isLiveAR {
                        Button(action: onReset) {
                            Image(systemName: "arrow.clockwise")
                                .frame(width: 44, height: 44)
                                .background(.white.opacity(0.10), in: Circle())
                        }
                        .foregroundStyle(.white)
                        .accessibilityLabel("重新定位调查区域")
                    }

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .frame(width: 44, height: 44)
                            .background(.white.opacity(0.10), in: Circle())
                    }
                    .foregroundStyle(.white)
                    .accessibilityLabel("离开调查")
                }
            }

            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Text("现场调查")
                        .font(.caption.bold())
                    Text("\(current + 1)/\(total)")
                        .font(.caption2.bold().monospacedDigit())
                        .foregroundStyle(.white.opacity(0.68))
                }
                .foregroundStyle(.white)

                HStack(spacing: 6) {
                    ForEach(0..<total, id: \.self) { index in
                        Capsule()
                            .fill(
                                index <= current
                                    ? PQColor.sprout
                                    : Color.white.opacity(0.20)
                            )
                            .frame(width: index == current ? 24 : 8, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
        }
        .padding(8)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(reduceTransparency ? Color.black.opacity(0.78) : Color.black.opacity(0.46))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(.white.opacity(0.16), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }
}

private struct ObservationReticle: View {
    let symbol: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28)
                .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [14, 9]))
                .frame(width: 250, height: 250)

            Circle()
                .stroke(PQColor.sunlight.opacity(0.9), lineWidth: 2)
                .frame(width: 74, height: 74)

            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(.white)
        }
        .shadow(color: .black.opacity(0.22), radius: 12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("将观察对象放入取景框")
    }
}

private enum InvestigationViewportCoordinateSpace {
    static let name = "plantquest-investigation-viewport"
}

private struct ObservationReticleFramePreferenceKey: PreferenceKey {
    static let defaultValue: CGRect = .zero

    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next.width > 0, next.height > 0 {
            value = next
        }
    }
}

private struct SuspectCard: View {
    let suspect: Suspect
    let isSelected: Bool
    let disposition: SuspectDisposition
    let assessedCount: Int
    let evidenceCount: Int
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var exclusionStrokeProgress = 0.0

    private var isExcluded: Bool {
        disposition == .excluded
    }

    private var usesSelectedFill: Bool {
        isSelected && !isExcluded
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: PQSpacing.sm) {
                HStack {
                    Image(systemName: suspect.symbol)
                        .font(.title2)
                        .foregroundStyle(usesSelectedFill ? .white : PQColor.forest)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(
                            usesSelectedFill
                                ? .white
                                : (
                                    isSelected
                                        ? PQColor.forest
                                        : PQColor.mutedInk.opacity(0.45)
                                )
                        )
                }
                Text(suspect.name)
                    .font(.headline)
                    .foregroundStyle(usesSelectedFill ? .white : PQColor.ink)
                Text(suspect.subtitle)
                    .font(.caption)
                    .foregroundStyle(
                        usesSelectedFill ? .white.opacity(0.82) : PQColor.mutedInk
                    )
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                HStack(spacing: 5) {
                    Image(systemName: disposition.symbol)
                    Text(disposition.title)
                    Spacer()
                    Text("\(assessedCount)/\(evidenceCount)")
                        .monospacedDigit()
                }
                .font(.caption2.bold())
                .foregroundStyle(
                    usesSelectedFill ? .white.opacity(0.9) : disposition.color
                )
            }
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .topLeading)
            .padding(PQSpacing.md)
            .background(
                usesSelectedFill
                    ? PQColor.forestSolid
                    : PQColor.parchment.opacity(isExcluded ? 0.76 : 0.92),
                in: RoundedRectangle(cornerRadius: 22)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .stroke(
                        isSelected
                            ? PQColor.forest
                            : PQColor.forest.opacity(
                                contrast == .increased ? 0.28 : 0.1
                            ),
                        lineWidth: isSelected ? 2 : 1
                    )
            }
            .overlay {
                PencilExclusionStroke()
                    .trim(from: 0, to: exclusionStrokeProgress)
                    .stroke(
                        PQColor.mutedInk.opacity(contrast == .increased ? 0.82 : 0.60),
                        style: StrokeStyle(
                            lineWidth: contrast == .increased ? 2.8 : 2.2,
                            lineCap: .round,
                            lineJoin: .round
                        )
                    )
                    .padding(13)
                    .opacity(isExcluded ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain)
        .scaleEffect(isExcluded && !reduceMotion ? 0.965 : 1)
        .opacity(isExcluded && contrast != .increased ? 0.78 : 1)
        .animation(reduceMotion ? nil : PQMotion.selection, value: disposition)
        .onAppear {
            exclusionStrokeProgress = isExcluded ? 1 : 0
        }
        .onChange(of: isExcluded) {
            withAnimation(
                reduceMotion
                    ? nil
                    : .easeInOut(duration: 0.34)
            ) {
                exclusionStrokeProgress = isExcluded ? 1 : 0
            }
        }
        .accessibilityLabel("\(suspect.name)，\(suspect.subtitle)")
        .accessibilityValue(
            "\(disposition.title)，已检验 \(assessedCount) 项，共 \(evidenceCount) 项"
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CandidateReferenceCard: View {
    let suspect: Suspect
    let comparisonQuestion: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: suspect.symbol)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(PQColor.mossSolid, in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 3) {
                    Text("候选知识 · 先读再检验")
                        .font(.caption2.bold())
                        .foregroundStyle(PQColor.moss)
                    Text(suspect.subtitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(PQColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Label(comparisonQuestion, systemImage: "scope")
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                .fixedSize(horizontal: false, vertical: true)

            Text("下面每次只比较一条证据；系统在你先做判断后，才给出参考知识。")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PQColor.forest)
        }
        .padding(14)
        .background(
            LinearGradient(
                colors: [PQColor.sprout.opacity(0.15), PQColor.paper.opacity(0.72)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
        }
    }
}

private struct PencilExclusionStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(
            to: CGPoint(
                x: rect.minX + rect.width * 0.08,
                y: rect.minY + rect.height * 0.68
            )
        )
        path.addCurve(
            to: CGPoint(
                x: rect.minX + rect.width * 0.92,
                y: rect.minY + rect.height * 0.34
            ),
            control1: CGPoint(
                x: rect.minX + rect.width * 0.34,
                y: rect.minY + rect.height * 0.62
            ),
            control2: CGPoint(
                x: rect.minX + rect.width * 0.66,
                y: rect.minY + rect.height * 0.40
            )
        )
        return path
    }
}

private struct ReasoningStepsStrip: View {
    private let steps = [
        ("1", "读知识"),
        ("2", "应用到证据"),
        ("3", "处理冲突"),
        ("4", "讲出解释")
    ]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            horizontalSteps

            VStack(alignment: .leading, spacing: 9) {
                ForEach(steps, id: \.0) { step in
                    stepLabel(step)
                }
            }
        }
        .paperCard(padding: 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("推理分四步：读取相关知识，应用到现场证据，处理冲突，讲出解释")
    }

    private var horizontalSteps: some View {
        HStack(spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                stepLabel(step)
                    .frame(maxWidth: .infinity)

                if index < steps.count - 1 {
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold())
                        .foregroundStyle(PQColor.mutedInk.opacity(0.52))
                }
            }
        }
    }

    private func stepLabel(_ step: (String, String)) -> some View {
        HStack(spacing: 6) {
            Text(step.0)
                .font(.caption2.bold())
                .foregroundStyle(PQColor.deepCanopy)
                .frame(width: 22, height: 22)
                .background(PQColor.leafAccent, in: RoundedRectangle(cornerRadius: 8))
            Text(step.1)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(PQColor.ink)
                .lineLimit(2)
        }
    }
}

private struct EvidenceRelationLegend: View {
    private let items: [(EvidenceRelation, String)] = [
        (.supports, "观察与它的常见痕迹吻合"),
        (.conflicts, "观察与它的常见痕迹相反"),
        (.uncertain, "这条观察暂时分不出高下")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                Text("判断每条证据")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(PQColor.ink)
                Spacer()
                Text("三种标记")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(PQColor.mutedInk)
            }

            ForEach(items, id: \.0) { relation, explanation in
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: relation.symbol)
                        .font(.caption.bold())
                        .foregroundStyle(relation.color)
                        .frame(width: 26, height: 26)
                        .background(relation.color.opacity(0.12), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(relation.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PQColor.ink)
                        Text(explanation)
                            .font(.caption2)
                            .foregroundStyle(PQColor.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(relation.color.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .paperCard(padding: 12)
    }
}

private struct ReasoningDecisionPanel: View {
    let suspect: Suspect
    let relations: [EvidenceRelation]
    let disposition: SuspectDisposition
    let onSelect: (SuspectDisposition) -> Void

    private var matchingCount: Int {
        relations.filter { $0 == .supports }.count
    }

    private var conflictingCount: Int {
        relations.filter { $0 == .conflicts }.count
    }

    private var uncertainCount: Int {
        relations.filter { $0 == .uncertain }.count
    }

    private var decisionReading: (title: String, message: String, symbol: String, color: Color) {
        if conflictingCount > matchingCount {
            return (
                "先处理冲突证据",
                "冲突比支持更多。先回到证据照片，确认是不是把不同位置的痕迹混在了一起。",
                "exclamationmark.triangle.fill",
                PQColor.terracotta
            )
        }
        if matchingCount >= 2 && conflictingCount == 0 {
            return (
                "证据暂时一致",
                "目前没有明显冲突，但仍要说明哪些观察还不能单独下结论。",
                "checkmark.circle.fill",
                PQColor.moss
            )
        }
        return (
            "证据还不够集中",
            "支持、冲突和不确定同时存在。可以保留这个候选，也可以回到现场重新核对关键位置。",
            "questionmark.circle.fill",
            PQColor.mutedInk
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                SectionEyebrow(text: "证据核对完成")
                Text("要保留“\(suspect.name)”吗？")
                    .font(.title3.bold())
                    .foregroundStyle(PQColor.ink)
                Text("不是数票决定答案：先看冲突是否关键，再判断现有证据能否解释全部现场。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                relationCount("更符合", count: matchingCount, color: PQColor.moss)
                relationCount("不符合", count: conflictingCount, color: PQColor.terracotta)
                relationCount("不能确定", count: uncertainCount, color: PQColor.mutedInk)
            }

            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(decisionReading.title)
                        .font(.caption.weight(.bold))
                    Text(decisionReading.message)
                        .font(.caption2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: decisionReading.symbol)
                    .font(.headline)
            }
            .foregroundStyle(decisionReading.color)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                decisionReading.color.opacity(0.10),
                in: RoundedRectangle(cornerRadius: 14)
            )

            Button {
                onSelect(.retained)
            } label: {
                Label("保留为当前结论", systemImage: "checkmark.seal.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .accessibilityAddTraits(disposition == .retained ? .isSelected : [])

            HStack(spacing: 10) {
                Button {
                    onSelect(.excluded)
                } label: {
                    Label("排除它", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(PQColor.terracotta)

                Button {
                    onSelect(.needsMoreEvidence)
                } label: {
                    Label("证据不足", systemImage: "questionmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(PQColor.mutedInk)
            }
        }
        .paperCard()
    }

    private func relationCount(
        _ title: String,
        count: Int,
        color: Color
    ) -> some View {
        VStack(spacing: 3) {
            Text("\(count)")
                .font(.title3.bold().monospacedDigit())
            Text(title)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 9)
        .background(color.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct EvidenceAssessmentCard: View {
    let evidence: Evidence
    let suspectName: String
    let observation: String?
    let selection: EvidenceRelation?
    let feedback: String?
    let onSelect: (EvidenceRelation) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 11) {
                Image(systemName: evidence.symbol)
                    .font(.headline)
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 40, height: 40)
                    .background(PQColor.sprout.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 3) {
                    Text(evidence.title)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text(observation == nil ? "调查提示" : "我的观察")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(PQColor.moss)
                    Text(observation ?? evidence.instruction)
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("对“\(suspectName)”来说，这项证据意味着：")
                .font(.caption.weight(.semibold))
                .foregroundStyle(PQColor.ink)

            HStack(spacing: 7) {
                ForEach(EvidenceRelation.allCases, id: \.self) { relation in
                    Button {
                        onSelect(relation)
                    } label: {
                        Label(relation.title, systemImage: relation.symbol)
                            .font(.caption2.bold())
                            .frame(maxWidth: .infinity)
                            .frame(minHeight: 44)
                            .foregroundStyle(selection == relation ? .white : relation.color)
                            .background(
                                selection == relation
                                    ? relation.color
                                    : relation.color.opacity(0.08),
                                in: RoundedRectangle(cornerRadius: 11)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == relation ? .isSelected : [])
                }
            }

            if let feedback {
                Label(feedback, systemImage: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(PQColor.forest)
                    .lineSpacing(3)
                    .transition(.opacity)
            }
        }
        .paperCard(padding: 14)
    }
}

private extension EvidenceRelation {
    var title: String {
        switch self {
        case .supports: "更符合"
        case .conflicts: "不符合"
        case .uncertain: "不能确定"
        }
    }

    var symbol: String {
        switch self {
        case .supports: "checkmark.circle.fill"
        case .conflicts: "arrow.left.arrow.right.circle.fill"
        case .uncertain: "questionmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .supports: PQColor.moss
        case .conflicts: PQColor.terracotta
        case .uncertain: PQColor.mutedInk
        }
    }
}

private extension SuspectDisposition {
    var title: String {
        switch self {
        case .retained: "保留嫌疑"
        case .excluded: "已排除"
        case .needsMoreEvidence: "需要证据"
        }
    }

    var actionTitle: String {
        switch self {
        case .retained: "保留嫌疑"
        case .excluded: "排除"
        case .needsMoreEvidence: "需要证据"
        }
    }

    var symbol: String {
        switch self {
        case .retained: "pin.fill"
        case .excluded: "pencil.line"
        case .needsMoreEvidence: "questionmark"
        }
    }

    var color: Color {
        switch self {
        case .retained: PQColor.moss
        case .excluded: PQColor.mutedInk
        case .needsMoreEvidence: PQColor.terracotta
        }
    }
}

private struct EvidenceChainRow: View {
    let text: String
    let isSupporting: Bool

    var body: some View {
        HStack(spacing: PQSpacing.sm) {
            Image(systemName: isSupporting ? "checkmark.circle.fill" : "questionmark.circle.fill")
                .foregroundStyle(isSupporting ? PQColor.moss : PQColor.terracotta)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(PQColor.ink)
            Spacer()
            Text(isSupporting ? "支持" : "待确认")
                .font(.caption.bold())
                .foregroundStyle(isSupporting ? PQColor.moss : PQColor.terracotta)
        }
    }
}

private struct ConclusionEvidenceAssembly: View {
    let evidence: [ConclusionEvidence]
    let conclusion: String
    let reduceMotion: Bool

    @State private var revealedCount = 0
    @State private var isConclusionVisible = false

    var body: some View {
        VStack(spacing: 9) {
            ForEach(Array(evidence.enumerated()), id: \.offset) { index, item in
                VStack(spacing: 7) {
                    EvidenceChainRow(
                        text: item.text,
                        isSupporting: item.isSupporting
                    )
                    .opacity(index < revealedCount ? 1 : 0)
                    .offset(y: reduceMotion || index < revealedCount ? 0 : 15)

                    if index < evidence.count - 1 {
                        Image(systemName: "arrow.down")
                            .font(.caption.bold())
                            .foregroundStyle(PQColor.moss.opacity(0.48))
                            .opacity(index + 1 < revealedCount ? 1 : 0)
                    }
                }
            }

            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("当前最合理的解释")
                        .font(.caption2.bold())
                        .opacity(0.72)
                    Text(conclusion)
                        .font(.headline)
                }
                Spacer()
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 16))
            .opacity(isConclusionVisible ? 1 : 0)
            .scaleEffect(reduceMotion || isConclusionVisible ? 1 : 0.94)
        }
        .task {
            revealedCount = 0
            isConclusionVisible = false
            if reduceMotion {
                revealedCount = evidence.count
                isConclusionVisible = true
                return
            }

            for count in 1...evidence.count {
                try? await Task.sleep(for: .milliseconds(170))
                guard !Task.isCancelled else { return }
                withAnimation(PQMotion.reveal) {
                    revealedCount = count
                }
            }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            withAnimation(PQMotion.emphasis) {
                isConclusionVisible = true
            }
        }
        .accessibilityElement(children: .contain)
    }
}
