import PhotosUI
import SwiftUI
import UIKit

struct PlantObservationFlowView: View {
    private enum Stage: Equatable {
        case chooseMethod
        case capture
        case identify
        case identityConfirmed
        case annotate
    }

    let revisitRecord: PlantObservationRecord?
    private let initialPhotoImageName: String?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var stage: Stage = .chooseMethod
    @State private var transitionEdge: Edge = .trailing
    @State private var source: PlantObservationSource = .notesOnly
    @State private var observationID = UUID().uuidString
    @State private var photoPath: String?
    @State private var selectedPlantID: String?
    @State private var traitObservations: [String: String] = [:]
    @State private var selectedEvidenceTraits: Set<String> = []
    @State private var selectedPhenologyMarkers: Set<PlantPhenologyMarker> = []
    @State private var selectedFindings: Set<PlantObservationFinding> = []
    @State private var continuesRevisit: Bool
    @State private var note = ""
    @State private var locationName = "校园内"
    @State private var selectedLens: ObservationLens = .outline
    @State private var isARAreaLocked = false
    @State private var arGuidance = "缓慢移动镜头，轻点植物附近的稳定表面。"
    @State private var arTrackingIssue: ARTrackingIssue?
    @State private var arClueGuidance: ARClueGuidanceState = .finding
    @State private var placedMarkerIndex: Int?
    @State private var arResetToken = 0
    @State private var arRecoveryToken = 0
    @State private var captureRequestToken = 0
    @State private var captureGuideFrame = CGRect.zero
    @State private var zoomFactor: CGFloat = 1
    @State private var isCapturing = false
    @State private var cameraExplanationSource: PlantObservationSource?
    @State private var cameraIssue: CameraAccessStatus?
    @State private var saveError: String?
    @State private var showObservationSavedFeedback = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isImportingPhoto = false
    @State private var edgeSwipeDistance: CGFloat = 0

    private var stageTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .move(edge: transitionEdge).combined(with: .opacity),
                removal: .identity
            )
    }

    init(
        revisitRecord: PlantObservationRecord? = nil,
        initialPhotoImageName: String? = nil
    ) {
        self.revisitRecord = revisitRecord
        self.initialPhotoImageName = initialPhotoImageName
        _selectedPlantID = State(initialValue: revisitRecord?.hypothesisPlantID)
        _continuesRevisit = State(initialValue: revisitRecord != nil)
        _locationName = State(
            initialValue: revisitRecord.flatMap {
                $0.locationName.isEmpty ? nil : $0.locationName
            } ?? "校园内"
        )
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                PQColor.canvas.ignoresSafeArea()

                stageContent(for: stage)
                    .id(stage)
                    .transition(stageTransition)
                    .zIndex(1)

                if let previousStage, edgeSwipeDistance > 0 {
                    stageContent(for: previousStage)
                        .id("edge-preview-\(previousStage)")
                        .frame(width: proxy.size.width)
                        .offset(x: -proxy.size.width + edgeSwipeDistance)
                        .zIndex(2)
                }
            }
            .overlay(alignment: .leading) { edgeBackIndicator }
            .simultaneousGesture(edgeBackGesture(containerWidth: proxy.size.width))
        }
        .sheet(
            isPresented: Binding(
                get: { cameraExplanationSource != nil },
                set: { if !$0 { cameraExplanationSource = nil } }
            )
        ) {
            cameraPermissionExplanation
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(30)
        }
        .alert(
            "无法使用相机",
            isPresented: Binding(
                get: { cameraIssue != nil },
                set: { if !$0 { cameraIssue = nil } }
            )
        ) {
            if cameraIssue == .denied {
                Button("前往系统设置") { openAppSettings() }
            }
            Button("改用现场笔记") {
                cameraIssue = nil
                beginNotesOnly()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("不提供相机权限也能记录文字观察；自由观察不会载入任何演示照片。")
        }
        .alert(
            "观察未保存",
            isPresented: Binding(
                get: { saveError != nil },
                set: { if !$0 { saveError = nil } }
            )
        ) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(saveError ?? "请稍后重试。")
        }
        .task(id: selectedPhotoItem) {
            await loadSelectedPhoto()
        }
        .task {
            loadInitialPhotoIfNeeded()
        }
    }

    @ViewBuilder
    private func stageContent(for stage: Stage) -> some View {
        switch stage {
        case .chooseMethod:
            methodPicker
        case .capture:
            captureStage
        case .identify:
            identificationStage
        case .identityConfirmed:
            identityConfirmationStage
        case .annotate:
            annotationStage
        }
    }

    private var previousStage: Stage? {
        switch stage {
        case .chooseMethod:
            nil
        case .capture:
            .chooseMethod
        case .identify:
            source == .notesOnly || source == .photoLibrary
                ? .chooseMethod
                : .capture
        case .identityConfirmed:
            .identify
        case .annotate:
            continuesRevisit ? .identify : .identityConfirmed
        }
    }

    private func edgeBackGesture(containerWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                guard
                    previousStage != nil,
                    value.startLocation.x <= 30,
                    value.translation.width > 0,
                    abs(value.translation.height) < value.translation.width
                else { return }
                edgeSwipeDistance = min(value.translation.width, containerWidth)
            }
            .onEnded { value in
                guard
                    let previousStage,
                    value.startLocation.x <= 30,
                    value.translation.width > 0,
                    abs(value.translation.height) < value.translation.width * 0.7
                else {
                    withAnimation(
                        reduceMotion ? nil : PQMotion.interactive
                    ) {
                        edgeSwipeDistance = 0
                    }
                    return
                }

                let width = max(containerWidth, 1)
                let progress = min(max(value.translation.width / width, 0), 1)
                let projectedProgress = min(
                    max(value.predictedEndTranslation.width / width, 0),
                    1
                )
                let shouldComplete = progress >= 0.34 || projectedProgress >= 0.58

                guard shouldComplete else {
                    withAnimation(
                        reduceMotion ? nil : PQMotion.interactive
                    ) {
                        edgeSwipeDistance = 0
                    }
                    return
                }

                // The previous stage is already sitting under the finger. Commit
                // without a second transition so it does not visibly jump back
                // to the edge after the gesture completes.
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) {
                    transitionEdge = .leading
                    edgeSwipeDistance = 0
                    stage = previousStage
                }
                HapticFeedback.selection()
            }
    }

    @ViewBuilder
    private var edgeBackIndicator: some View {
        if previousStage != nil, edgeSwipeDistance > 0 {
            Image(systemName: edgeSwipeDistance > 74 ? "arrow.left" : "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(PQColor.forest)
                .frame(width: 38, height: 58)
                .background(.ultraThinMaterial, in: UnevenRoundedRectangle(
                    topLeadingRadius: 0,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 18,
                    topTrailingRadius: 18
                ))
                .offset(x: min(edgeSwipeDistance * 0.28, 22))
                .shadow(color: .black.opacity(0.12), radius: 8, x: 3, y: 2)
                .allowsHitTesting(false)
                .zIndex(4)
        }
    }

    private func navigate(to destination: Stage, from edge: Edge) {
        guard destination != stage else { return }
        transitionEdge = edge
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.navigation
            )
        ) {
            stage = destination
        }
    }

    private var methodPicker: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: revisitRecord == nil ? "自由发现" : "再次看看它",
                            subtitle: revisitRecord == nil
                                ? "从一株好奇的植物开始，留下证据，再作判断。"
                                : "从相同位置重新观察，看看它与上次相比发生了什么。",
                            symbol: "camera.macro",
                            accent: PQColor.moss,
                            kicker: revisitRecord == nil ? "自主探索" : "植物复访"
                        )

                        if let revisitRecord {
                            revisitContextCard(revisitRecord)
                        }

                        PlantQuestSectionHeading(
                            title: "选择取景方式",
                            subtitle: nil
                        )

                        VStack(spacing: PQSpacing.sm) {
                            if ARInvestigationView.isSupported {
                                ObservationMethodButton(
                                    title: "在植物上做 AR 标记",
                                    subtitle: "选择观察镜片，把标记放到真实叶片或树皮上",
                                    symbol: "arkit",
                                    accent: PQColor.terracotta,
                                    isPrimary: true
                                ) {
                                    prepareLiveCapture(.augmentedReality)
                                }
                            }

                            ObservationMethodButton(
                                title: "拍一张现场照片",
                                subtitle: "记录眼前的整株或局部细节",
                                symbol: "camera.fill",
                                accent: PQColor.sky,
                                isPrimary: !ARInvestigationView.isSupported
                            ) {
                                prepareLiveCapture(.camera)
                            }

                            PhotosPicker(
                                selection: $selectedPhotoItem,
                                matching: .images,
                                photoLibrary: .shared()
                            ) {
                                ObservationMethodLabel(
                                    title: isImportingPhoto ? "正在载入…" : "从相册选择",
                                    subtitle: "用刚刚拍下的植物开始观察",
                                    symbol: "photo.on.rectangle.angled",
                                    accent: PQColor.terracotta,
                                    isPrimary: false
                                )
                            }
                            .buttonStyle(ObservationMethodCardButtonStyle())
                            .disabled(isImportingPhoto)
                            .accessibilityIdentifier("free-discovery-photo-library")

                            ObservationMethodButton(
                                title: "只记下眼前所见",
                                subtitle: "不拍照也可以记录叶形、叶缘、叶序和叶脉",
                                symbol: "square.and.pencil",
                                accent: PQColor.moss,
                                isPrimary: false
                            ) {
                                beginNotesOnly()
                            }
                        }

                        HStack(spacing: 7) {
                            ForEach(["候选", "观察", "推理", "收录"], id: \.self) { title in
                                Text(title)
                                    .font(.caption2.bold())
                                    .foregroundStyle(PQColor.forest)
                                    .frame(maxWidth: .infinity, minHeight: 32)
                                    .background(PQColor.sprout.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                    .frame(maxWidth: 720)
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

    private var captureStage: some View {
        ZStack {
            if source == .augmentedReality {
                ARInvestigationView(
                    purpose: .evidenceCollection,
                    isAreaLocked: $isARAreaLocked,
                    guidance: $arGuidance,
                    trackingIssue: $arTrackingIssue,
                    clueGuidance: $arClueGuidance,
                    placedEvidenceIndex: $placedMarkerIndex,
                    resetToken: arResetToken,
                    recoveryToken: arRecoveryToken,
                    captureRequestToken: captureRequestToken,
                    activeEvidenceIndex: 0,
                    activeObservationLens: selectedLens,
                    totalEvidenceCount: 1,
                    captureGuideFrame: captureGuideFrame,
                    onCapture: saveCapturedImage,
                    onCaptureFailure: { message in
                        isCapturing = false
                        saveError = message
                    }
                )
                .ignoresSafeArea()
            } else {
                CameraEvidenceCaptureView(
                    captureRequestToken: captureRequestToken,
                    zoomFactor: zoomFactor,
                    onCapture: saveCapturedImage,
                    onFailure: { message in
                        isCapturing = false
                        saveError = message
                    }
                )
                .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                liveCaptureHeader
                Spacer()

                FreeObservationReticle()
                    .background {
                        GeometryReader { proxy in
                            Color.clear.preference(
                                key: FreeObservationGuideFrameKey.self,
                                value: proxy.frame(in: .named("free-observation-capture"))
                            )
                        }
                    }

                Spacer()
                liveCapturePanel
                    .padding(.horizontal, PQSpacing.md)
                    .safeAreaPadding(.bottom, 8)
                    .padding(.bottom, 8)
            }
        }
        .coordinateSpace(name: "free-observation-capture")
        .onPreferenceChange(FreeObservationGuideFrameKey.self) { frame in
            if frame.width > 0, frame.height > 0 {
                captureGuideFrame = frame
            }
        }
    }

    private var liveCaptureHeader: some View {
        HStack {
            Button {
                navigate(to: .chooseMethod, from: .leading)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 46, height: 46)
                    .background(.black.opacity(0.38), in: Circle())
            }
            .accessibilityLabel("返回选择记录方式")

            VStack(alignment: .leading, spacing: 2) {
                Text(source == .augmentedReality ? "AR 植物标记" : "拍下观察对象")
                    .font(.headline.bold())
                Text(source == .augmentedReality ? "标记要观察的位置" : "让植物细节保持清楚")
                    .font(.caption)
                    .opacity(0.78)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: 46, height: 46)
                    .background(.black.opacity(0.38), in: Circle())
            }
            .accessibilityLabel("关闭自由观察")
        }
        .foregroundStyle(.white)
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }

    private var liveCapturePanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            if source == .augmentedReality {
                Text(isARAreaLocked ? "把观察钉放到植物上" : "先建立观察区域")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(arGuidance)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)

                HStack(spacing: 8) {
                    ForEach(ObservationLens.allCases) { lens in
                        Button {
                            selectedLens = lens
                            placedMarkerIndex = nil
                            HapticFeedback.selection()
                        } label: {
                            Label(lens.title, systemImage: lens.symbol)
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(selectedLens == lens ? .white : PQColor.forest)
                        .background(
                            selectedLens == lens ? PQColor.forestSolid : PQColor.sprout.opacity(0.14),
                            in: RoundedRectangle(cornerRadius: 13)
                        )
                        .accessibilityAddTraits(selectedLens == lens ? .isSelected : [])
                    }
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("保留整株与一个清楚细节")
                            .font(.headline)
                        Text("照片仅用于回看，不会自动公布植物名称")
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                    }
                    Spacer()
                    Button {
                        zoomFactor = zoomFactor > 1 ? 1 : 1.6
                        HapticFeedback.selection()
                    } label: {
                        Text(zoomFactor > 1 ? "1×" : "1.6×")
                            .font(.caption.bold().monospacedDigit())
                            .frame(width: 46, height: 40)
                            .background(PQColor.sprout.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(PQColor.forest)
                }
            }

            Button {
                isCapturing = true
                captureRequestToken += 1
            } label: {
                Label(
                    isCapturing ? "正在保存…" : "保存画面，记录特征",
                    systemImage: isCapturing ? "hourglass" : "camera.fill"
                )
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(
                isCapturing
                    || (source == .augmentedReality
                        && (!isARAreaLocked || placedMarkerIndex != 0))
            )
            .opacity(
                source == .augmentedReality
                    && (!isARAreaLocked || placedMarkerIndex != 0) ? 0.48 : 1
            )
        }
        .padding(16)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.22), radius: 22, y: 10)
    }

    private var identificationStage: some View {
        ZStack {
            observationBackdrop

            VStack(spacing: 0) {
                observationTopBar(
                    title: continuesRevisit ? "确认是同一株" : "确认植物身份",
                    subtitle: continuesRevisit ? "对照位置与上次记录" : "候选不会替你作决定"
                )
                Spacer()
                if continuesRevisit, let revisitRecord {
                    revisitConfirmation(record: revisitRecord)
                        .padding(.horizontal, PQSpacing.md)
                        .padding(.bottom, 12)
                } else {
                    PlantRecognitionWorkbench(
                        plants: Array(SampleContent.plants.prefix(4)),
                        selectedPlantID: selectedPlantID,
                        observations: traitObservations,
                        photoPath: photoPath,
                        showsDemoPhoto: false,
                        onSelectPlant: { selectedPlantID = $0 },
                        onRecordTrait: { trait, value in
                            traitObservations[trait.rawValue] = value
                        },
                        onContinue: {
                            navigate(to: .identityConfirmed, from: .trailing)
                        }
                    )
                    .frame(maxHeight: 590)
                    .padding(.horizontal, PQSpacing.md)
                    .padding(.bottom, 12)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var identityConfirmationStage: some View {
        ZStack {
            observationBackdrop

            VStack(spacing: 0) {
                observationTopBar(
                    title: "身份已确认",
                    subtitle: "要不要把今天的状态也留下？"
                )

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 52, height: 52)
                            .background(PQColor.forestSolid, in: RoundedRectangle(cornerRadius: 16))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(selectedPlant?.name ?? "这株植物")
                                .font(.title2.bold())
                                .foregroundStyle(PQColor.ink)
                            Text("你的判断已经记下")
                                .font(.subheadline)
                                .foregroundStyle(PQColor.mutedInk)
                        }
                        Spacer(minLength: 0)
                    }

                    Button {
                        navigate(to: .annotate, from: .trailing)
                        HapticFeedback.selection()
                    } label: {
                        Label("记录今天的状态", systemImage: "bookmark.fill")
                    }
                    .buttonStyle(PrimaryActionButtonStyle())

                    Button {
                        saveIdentityOnlyObservation()
                    } label: {
                        Label("先到这里", systemImage: "checkmark")
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(PQColor.forest)
                }
                .padding(20)
                .background(PQColor.elevated.opacity(0.97), in: RoundedRectangle(cornerRadius: 28))
                .overlay {
                    RoundedRectangle(cornerRadius: 28)
                        .stroke(.white.opacity(0.30), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.16), radius: 18, y: 10)
                .padding(.horizontal, PQSpacing.md)

                Spacer(minLength: 0)
            }
        }
    }

    private var annotationStage: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "身份已确认",
                            subtitle: "记录它今天的状态，之后才能看见真正的变化。",
                            symbol: "bookmark.fill",
                            accent: PQColor.terracotta,
                            kicker: "第二步 · 观察状态"
                        )

                        observationSummary

                        CodexContributionPreview(
                            topics: codexTopicsFromCurrentState,
                            hasStateSelection: canSaveObservation
                        )

                        phenologySection

                        findingSection

                        VStack(alignment: .leading, spacing: 8) {
                            Label("观察地点", systemImage: "mappin.and.ellipse")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            TextField("例如：图书馆花园东侧", text: $locationName)
                                .textFieldStyle(.plain)
                                .padding(14)
                                .background(PQColor.parchment, in: RoundedRectangle(cornerRadius: 16))
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Label("补充发现", systemImage: "text.bubble.fill")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            TextField(
                                "气味、树皮、花果，或仍然不能确定的地方……",
                                text: $note,
                                axis: .vertical
                            )
                            .lineLimit(4...7)
                            .textFieldStyle(.plain)
                            .padding(14)
                            .background(PQColor.parchment, in: RoundedRectangle(cornerRadius: 16))
                        }

                    }
                    .frame(maxWidth: PQLayout.contentMaxWidth)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, PQLayout.screenPadding)
                    .padding(.bottom, 110)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: saveObservation) {
                    Label(
                        canSaveObservation
                            ? (continuesRevisit ? "保存本次复访" : "保存今天的状态")
                            : "选择一项今天的状态",
                        systemImage: canSaveObservation ? "leaf.fill" : "circle.dashed"
                    )
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(!canSaveObservation)
                .padding(.horizontal, PQSpacing.md)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("上一步") {
                        navigate(to: previousStage ?? .chooseMethod, from: .leading)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .overlay {
                if showObservationSavedFeedback {
                    ObservationSavedFeedback()
                        .transition(.scale.combined(with: .opacity))
                        .zIndex(10)
                }
            }
        }
    }

    private var observationSummary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ObservationThumbnail(
                    photoPath: photoPath,
                    plant: selectedPlant,
                    size: 82,
                    accessibilityLabel: "观察照片缩略图",
                    accessibilityIdentifier: "observation-summary-thumbnail"
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text("暂时假设")
                        .font(.caption2.bold())
                        .foregroundStyle(PQColor.terracotta)
                    Text(selectedPlant?.name ?? "尚未命名")
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Label(source.title, systemImage: source.symbol)
                        .font(.caption)
                        .foregroundStyle(PQColor.moss)
                }
                Spacer(minLength: 0)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(recordedTraitPairs, id: \.key) { evidence in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(evidence.title)
                            .font(.caption2.bold())
                            .foregroundStyle(PQColor.moss)
                        Text(evidence.value)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(PQColor.ink)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(10)
                    .background(PQColor.sprout.opacity(0.10), in: RoundedRectangle(cornerRadius: 13))
                }
            }
        }
        .paperCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("observation-summary-card")
    }

    private var phenologySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("今天看到", systemImage: "calendar.badge.clock")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Spacer()
                SeasonBadge(season: ObservationSeason(date: .now), isSelected: true)
            }

            ForEach(PlantPhenologyCategory.allCases, id: \.rawValue) { category in
                VStack(alignment: .leading, spacing: 7) {
                    Text(
                        category == .foliage
                            && !PlantPhenologyMarker.allCases.contains(where: {
                                $0.category == .foliage
                                    && ($0 == .swellingBud || $0 == .flowerBud)
                                    && $0.isApplicable(to: selectedPlant)
                            })
                            ? "叶片状态"
                            : category.title
                    )
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.mutedInk)

                    LazyVGrid(
                        columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                        spacing: 7
                    ) {
                    ForEach(
                        PlantPhenologyMarker.allCases.filter {
                            $0.category == category && $0.isApplicable(to: selectedPlant)
                        }
                    ) { marker in
                            let isSelected = selectedPhenologyMarkers.contains(marker)
                            Button {
                                selectPhenologyMarker(marker)
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: marker.symbol)
                                        .font(.body.bold())
                                    Text(marker.title)
                                        .font(.caption2.bold())
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.82)
                                }
                                .foregroundStyle(isSelected ? Color.white : PQColor.forest)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(
                                    isSelected
                                        ? PQColor.forestSolid
                                        : PQColor.sprout.opacity(0.11),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(
                                            isSelected
                                                ? PQColor.sunlight.opacity(0.62)
                                                : PQColor.forest.opacity(0.09),
                                            lineWidth: isSelected ? 1.5 : 1
                                        )
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                }
            }
        }
        .paperCard()
        .accessibilityIdentifier("phenology-marker-section")
    }

    private var findingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("当次发现", systemImage: "eye.circle.fill")
                .font(.headline)
                .foregroundStyle(PQColor.ink)

            LazyVGrid(
                columns: [GridItem(.flexible()), GridItem(.flexible())],
                spacing: 8
            ) {
                ForEach(PlantObservationFinding.allCases) { finding in
                    let isSelected = selectedFindings.contains(finding)
                    Button {
                        toggleFinding(finding)
                    } label: {
                        Label(finding.title, systemImage: finding.symbol)
                            .font(.caption.bold())
                            .foregroundStyle(isSelected ? Color.white : PQColor.forest)
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(
                                isSelected ? PQColor.forestSolid : PQColor.sprout.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 14)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .paperCard()
        .accessibilityIdentifier("observation-finding-section")
    }

    private func revisitConfirmation(record: PlantObservationRecord) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ObservationThumbnail(
                    photoPath: record.photoPath,
                    plant: selectedPlant,
                    size: 92,
                    accessibilityLabel: "上次观察照片",
                    accessibilityIdentifier: "revisit-reference-thumbnail"
                )
                VStack(alignment: .leading, spacing: 5) {
                    Text(selectedPlant?.name ?? "这株植物")
                        .font(.title2.bold())
                        .foregroundStyle(PQColor.ink)
                    Label(
                        record.locationName.isEmpty ? "地点未填写" : record.locationName,
                        systemImage: "mappin.and.ellipse"
                    )
                    Text("上次 · \(record.createdAt.formatted(date: .abbreviated, time: .omitted))")
                }
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
                Spacer(minLength: 0)
            }

            Button {
                navigate(to: .annotate, from: .trailing)
                HapticFeedback.selection()
            } label: {
                Label("是同一株，记录今天", systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(PrimaryActionButtonStyle())

            Button {
                continuesRevisit = false
                selectedPlantID = nil
                traitObservations = [:]
                selectedEvidenceTraits = []
                HapticFeedback.selection()
            } label: {
                Label("不是同一株，重新确认", systemImage: "arrow.triangle.2.circlepath")
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.plain)
            .foregroundStyle(PQColor.forest)
        }
        .paperCard()
        .accessibilityIdentifier("revisit-plant-confirmation")
    }

    private var observationBackdrop: some View {
        GeometryReader { proxy in
            Group {
                if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                        .overlay(.black.opacity(0.24))
                } else {
                    PaperBackground()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
    }

    private func observationTopBar(title: String, subtitle: String) -> some View {
        let usesPhotoBackdrop = photoPath != nil

        return HStack(spacing: 10) {
            Button {
                navigate(to: previousStage ?? .chooseMethod, from: .leading)
            } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .background(
                        usesPhotoBackdrop
                            ? Color.black.opacity(0.34)
                            : PQColor.forest.opacity(0.10),
                        in: Circle()
                    )
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline.bold())
                Text(subtitle).font(.caption).opacity(0.78)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
                    .background(
                        usesPhotoBackdrop
                            ? Color.black.opacity(0.34)
                            : PQColor.forest.opacity(0.10),
                        in: Circle()
                    )
            }
        }
        .foregroundStyle(usesPhotoBackdrop ? Color.white : PQColor.ink)
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }

    private var selectedPlant: PlantProfile? {
        guard let selectedPlantID else { return nil }
        return SampleContent.plants.first { $0.id == selectedPlantID }
    }

    private var recordedTraitPairs: [(key: String, title: String, value: String)] {
        PlantRecognitionTrait.allCases.compactMap { trait in
            traitObservations[trait.rawValue].map { (trait.rawValue, trait.title, $0) }
        }
    }

    private var requiredEvidenceCount: Int {
        min(2, recordedTraitPairs.count)
    }

    private var canSaveObservation: Bool {
        guard selectedPlantID != nil else { return false }
        return !selectedPhenologyMarkers.isEmpty
            || !selectedFindings.isEmpty
            || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func toggleEvidence(_ key: String) {
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.selection
            )
        ) {
            if selectedEvidenceTraits.contains(key) {
                selectedEvidenceTraits.remove(key)
            } else if selectedEvidenceTraits.count < requiredEvidenceCount {
                selectedEvidenceTraits.insert(key)
            } else if let firstSelected = recordedTraitPairs.first(where: {
                selectedEvidenceTraits.contains($0.key)
            }) {
                selectedEvidenceTraits.remove(firstSelected.key)
                selectedEvidenceTraits.insert(key)
            }
        }
        HapticFeedback.selection()
    }

    private func selectPhenologyMarker(_ marker: PlantPhenologyMarker) {
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.selection
            )
        ) {
            if selectedPhenologyMarkers.contains(marker) {
                selectedPhenologyMarkers.remove(marker)
            } else {
                selectedPhenologyMarkers = Set(
                    selectedPhenologyMarkers.filter { $0.category != marker.category }
                )
                selectedPhenologyMarkers.insert(marker)
            }
        }
        HapticFeedback.selection()
    }

    private func toggleFinding(_ finding: PlantObservationFinding) {
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.selection
            )
        ) {
            if selectedFindings.contains(finding) {
                selectedFindings.remove(finding)
            } else if finding == .noVisibleChange {
                selectedFindings = [.noVisibleChange]
            } else {
                selectedFindings.remove(.noVisibleChange)
                selectedFindings.insert(finding)
            }
        }
        HapticFeedback.selection()
    }

    private func evidenceSelectionOrder(_ key: String) -> Int? {
        recordedTraitPairs
            .filter { selectedEvidenceTraits.contains($0.key) }
            .firstIndex { $0.key == key }
            .map { $0 + 1 }
    }

    private func prepareLiveCapture(_ source: PlantObservationSource) {
        let status = CameraPermission.status
        switch CameraEntryPolicy.decision(for: status) {
        case .begin:
            beginLiveCapture(source)
        case .explainBeforeRequest:
            cameraExplanationSource = source
        case .offerFallback:
            cameraIssue = status
        }
    }

    private func beginLiveCapture(_ source: PlantObservationSource) {
        self.source = source
        isARAreaLocked = false
        placedMarkerIndex = nil
        arResetToken += 1
        navigate(to: .capture, from: .trailing)
    }

    private func beginNotesOnly() {
        source = .notesOnly
        photoPath = nil
        navigate(to: .identify, from: .trailing)
    }

    @MainActor
    private func loadSelectedPhoto() async {
        guard let selectedPhotoItem else { return }
        isImportingPhoto = true
        defer {
            isImportingPhoto = false
            self.selectedPhotoItem = nil
        }

        do {
            guard
                let data = try await selectedPhotoItem.loadTransferable(type: Data.self),
                let image = UIImage(data: data)
            else {
                throw CocoaError(.fileReadCorruptFile)
            }
            source = .photoLibrary
            photoPath = try EvidencePhotoStore.save(
                image,
                questID: "free-observations",
                evidenceID: observationID
            )
            HapticFeedback.evidenceFound()
            navigate(to: .identify, from: .trailing)
        } catch {
            saveError = "无法载入这张照片：\(error.localizedDescription)"
        }
    }

    private func loadInitialPhotoIfNeeded() {
        guard
            let initialPhotoImageName,
            photoPath == nil,
            let image = UIImage(named: initialPhotoImageName)
        else { return }

        do {
            source = .photoLibrary
            photoPath = try EvidencePhotoStore.save(
                image,
                questID: "free-observations-ui-test",
                evidenceID: observationID
            )
            stage = .identify
        } catch {
            saveError = "测试照片无法载入：\(error.localizedDescription)"
        }
    }

    private func requestCameraAndBegin() {
        guard let requestedSource = cameraExplanationSource else { return }
        cameraExplanationSource = nil
        Task {
            let status = await CameraPermission.requestAccess()
            if status == .authorized {
                beginLiveCapture(requestedSource)
            } else {
                cameraIssue = status
            }
        }
    }

    private func saveCapturedImage(_ image: UIImage) {
        isCapturing = false
        do {
            photoPath = try EvidencePhotoStore.save(
                image,
                questID: "free-observations",
                evidenceID: observationID
            )
            HapticFeedback.evidenceFound()
            navigate(to: .identify, from: .trailing)
        } catch {
            saveError = "照片无法写入本地观察记录：\(error.localizedDescription)"
        }
    }

    private func saveObservation() {
        persistObservation(
            identityConfirmed: continuesRevisit
                ? (revisitRecord?.identityConfirmed ?? false)
                : true,
            includeCurrentState: true
        )
    }

    private func saveIdentityOnlyObservation() {
        persistObservation(identityConfirmed: true, includeCurrentState: false)
    }

    private func persistObservation(
        identityConfirmed: Bool,
        includeCurrentState: Bool
    ) {
        let subjectID = continuesRevisit
            ? (revisitRecord?.subjectID ?? revisitRecord?.seriesID ?? revisitRecord?.id)
            : observationID
        let record = PlantObservationRecord(
            id: observationID,
            source: source,
            hypothesisPlantID: selectedPlantID,
            traitObservations: traitObservations,
            note: includeCurrentState ? observationReasoningNote : "完成植物身份判断",
            locationName: locationName.trimmingCharacters(in: .whitespacesAndNewlines),
            photoPath: photoPath,
            observationLens: source == .augmentedReality ? selectedLens : nil,
            revisitOfID: continuesRevisit ? revisitRecord?.id : nil,
            seriesID: subjectID,
            phenologyMarkers: includeCurrentState
                ? selectedPhenologyMarkers.sorted { $0.rawValue < $1.rawValue }
                : [],
            subjectID: subjectID,
            findings: includeCurrentState
                ? selectedFindings.sorted { $0.rawValue < $1.rawValue }
                : [],
            identityConfirmed: identityConfirmed
        )
        appState.savePlantObservation(record)
        HapticFeedback.investigationCompleted()
        withAnimation(
            PQMotion.respectingReduceMotion(
                reduceMotion,
                preferred: PQMotion.emphasis
            )
        ) {
            showObservationSavedFeedback = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(720))
            dismiss()
        }
    }

    private var observationReasoningNote: String {
        let evidencePairs = selectedEvidenceTraits.isEmpty
            ? recordedTraitPairs
            : recordedTraitPairs.filter { selectedEvidenceTraits.contains($0.key) }
        let evidence = evidencePairs
            .map { "\($0.title)：\($0.value)" }
            .joined(separator: "；")
        let extra = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return extra.isEmpty ? evidence : "\(evidence)。补充：\(extra)"
    }

    private var codexTopicsFromCurrentState: [CodexKnowledgeTopic] {
        let observedTraits = Set(traitObservations.keys)
        let leafTraits = Set([
            PlantRecognitionTrait.leafShape.rawValue,
            PlantRecognitionTrait.leafMargin.rawValue,
            PlantRecognitionTrait.leafArrangement.rawValue,
            PlantRecognitionTrait.leafVein.rawValue
        ])
        var topics: [CodexKnowledgeTopic] = []

        if observedTraits.intersection(leafTraits).count >= 2 {
            topics.append(.leaf)
        }
        if observedTraits.contains(PlantRecognitionTrait.bark.rawValue) {
            topics.append(.bark)
        }
        if selectedPhenologyMarkers.contains(where: { $0.category == .flowerAndFruit }) {
            topics.append(.flowerFruit)
        }
        if !selectedPhenologyMarkers.isEmpty {
            topics.append(.season)
        }
        if canSaveObservation && (
            !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !selectedFindings.isEmpty
                || !recordedTraitPairs.isEmpty
        )
        {
            topics.append(.habitat)
        }
        if observedTraits.intersection(leafTraits).count >= 3 {
            topics.append(.comparison)
        }
        return topics
    }

    private func openAppSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private var cameraPermissionExplanation: some View {
        VStack(alignment: .leading, spacing: PQSpacing.lg) {
            Image(systemName: cameraExplanationSource == .augmentedReality ? "arkit" : "camera.fill")
                .font(.system(size: 36, weight: .bold))
                .foregroundStyle(PQColor.forest)
                .frame(width: 68, height: 68)
                .background(PQColor.sprout.opacity(0.18), in: RoundedRectangle(cornerRadius: 20))
            Text(cameraExplanationSource == .augmentedReality ? "允许使用相机进行 AR 标记" : "允许使用相机记录植物")
                .font(.title2.bold())
                .foregroundStyle(PQColor.ink)
            Text("照片只保存在本机。你也可以不授权，改用文字记录。")
                .font(.subheadline)
                .foregroundStyle(PQColor.mutedInk)
            Spacer(minLength: 0)
            Button("继续") { requestCameraAndBegin() }
                .buttonStyle(PrimaryActionButtonStyle())
            Button("改用现场笔记") {
                cameraExplanationSource = nil
                beginNotesOnly()
            }
            .font(.subheadline.bold())
            .frame(maxWidth: .infinity, minHeight: 44)
            .buttonStyle(.plain)
            .foregroundStyle(PQColor.forest)
        }
        .padding(PQSpacing.lg)
        .background(PQColor.fieldPaper)
    }

    private func revisitContextCard(_ record: PlantObservationRecord) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.title2.bold())
                .foregroundStyle(PQColor.terracotta)
                .frame(width: 52, height: 52)
                .background(PQColor.sunlight.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
            VStack(alignment: .leading, spacing: 3) {
                Text("上次记录 · \(record.createdAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.terracotta)
                Text(record.locationName.isEmpty ? "地点未填写" : record.locationName)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                HStack(spacing: 6) {
                    SeasonBadge(season: record.season, isSelected: false)
                    let applicableMarkers = record.recordedPhenologyMarkers.filter {
                        $0.isApplicable(to: selectedPlant)
                    }
                    if applicableMarkers.isEmpty {
                        Text("补一张新的季节切片")
                    } else {
                        Text(applicableMarkers.map(\.title).joined(separator: " · "))
                            .lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .paperCard()
    }
}

private struct ObservationSavedFeedback: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(PQColor.forest)
            Text("观察已记下")
                .font(.headline.bold())
                .foregroundStyle(PQColor.ink)
            Text("这株植物的下一次变化，会接着这里记录")
                .font(.caption)
                .foregroundStyle(PQColor.mutedInk)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(PQColor.sprout.opacity(0.34), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.14), radius: 18, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("观察已记下")
    }
}

private struct CodexContributionPreview: View {
    let topics: [CodexKnowledgeTopic]
    let hasStateSelection: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Image(systemName: hasStateSelection ? "books.vertical.fill" : "lock.open.fill")
                .font(.headline.bold())
                .foregroundStyle(hasStateSelection ? PQColor.forest : PQColor.mutedInk)
                .frame(width: 38, height: 38)
                .background(
                    hasStateSelection ? PQColor.sprout.opacity(0.22) : PQColor.parchment,
                    in: RoundedRectangle(cornerRadius: 12)
                )

            VStack(alignment: .leading, spacing: 6) {
                Text(hasStateSelection ? "本次记录会点亮" : "记录一项状态")
                    .font(.subheadline.bold())
                    .foregroundStyle(PQColor.ink)

                if topics.isEmpty {
                    Text("选择今天看到的状态，图鉴会标记对应知识。")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 48), spacing: 6)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(topics, id: \.self) { topic in
                            Text(topic.title)
                                .font(.caption2.bold())
                                .foregroundStyle(PQColor.forest)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(PQColor.sprout.opacity(0.16), in: Capsule())
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .background(
            LinearGradient(
                colors: [PQColor.sprout.opacity(0.12), PQColor.sunlight.opacity(0.10)],
                startPoint: .leading,
                endPoint: .trailing
            ),
            in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(PQColor.forest.opacity(0.10), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            topics.isEmpty
                ? "选择一项状态后，图鉴会标记对应知识"
                : "本次记录会点亮：\(topics.map(\.title).joined(separator: "、"))"
        )
    }
}

private struct ObservationMethodButton: View {
    let title: String
    let subtitle: String
    let symbol: String
    let accent: Color
    let isPrimary: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ObservationMethodLabel(
                title: title,
                subtitle: subtitle,
                symbol: symbol,
                accent: accent,
                isPrimary: isPrimary
            )
        }
        .buttonStyle(ObservationMethodCardButtonStyle())
    }
}

private struct ObservationMethodCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.982 : 1)
            .brightness(configuration.isPressed ? -0.025 : 0)
            .shadow(
                color: PQColor.forest.opacity(configuration.isPressed ? 0.03 : 0.07),
                radius: configuration.isPressed ? 2 : 7,
                y: configuration.isPressed ? 1 : 4
            )
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
    }
}

private struct EvidenceChoiceButtonStyle: ButtonStyle {
    let isSelected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965 : 1)
            .shadow(
                color: isSelected
                    ? PQColor.forest.opacity(configuration.isPressed ? 0.08 : 0.16)
                    : .clear,
                radius: configuration.isPressed ? 2 : 6,
                y: configuration.isPressed ? 1 : 3
            )
            .animation(reduceMotion ? nil : PQMotion.selection, value: isSelected)
            .animation(reduceMotion ? nil : PQMotion.press, value: configuration.isPressed)
    }
}

private struct ObservationMethodLabel: View {
    let title: String
    let subtitle: String
    let symbol: String
    let accent: Color
    let isPrimary: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title2.bold())
                .foregroundStyle(isPrimary ? .white : accent)
                .frame(width: 52, height: 52)
                .background(
                    isPrimary ? accent : accent.opacity(0.12),
                    in: RoundedRectangle(cornerRadius: 16)
                )
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(accent)
        }
        .padding(14)
        .background(
            isPrimary
                ? accent.opacity(0.10)
                : PQColor.parchment.opacity(0.88),
            in: RoundedRectangle(cornerRadius: 22)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .stroke(accent.opacity(isPrimary ? 0.28 : 0.10), lineWidth: 1)
        }
        .contentShape(Rectangle())
    }
}

private struct FreeObservationReticle: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 34)
                .stroke(.white.opacity(0.84), style: StrokeStyle(lineWidth: 2, dash: [12, 9]))
            Image(systemName: "leaf.fill")
                .font(.system(size: 50, weight: .light))
                .foregroundStyle(.white.opacity(0.70))
        }
        .frame(width: 260, height: 260)
        .shadow(color: .black.opacity(0.25), radius: 8)
        .accessibilityHidden(true)
    }
}

private struct FreeObservationGuideFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next.width > 0, next.height > 0 {
            value = next
        }
    }
}

struct PlantObservationRecordCard: View {
    let record: PlantObservationRecord
    let visitCount: Int
    let onOpen: () -> Void

    init(
        record: PlantObservationRecord,
        visitCount: Int = 1,
        onOpen: @escaping () -> Void
    ) {
        self.record = record
        self.visitCount = visitCount
        self.onOpen = onOpen
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 14) {
                ObservationThumbnail(
                    photoPath: record.photoPath,
                    plant: plant,
                    size: 84,
                    accessibilityLabel: "观察记录照片缩略图",
                    accessibilityIdentifier: "observation-record-thumbnail"
                )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        SeasonBadge(season: record.season, isSelected: false)
                        if visitCount > 1 {
                            Text("\(visitCount) 次观察")
                                .font(.caption2.bold())
                                .foregroundStyle(PQColor.mutedInk)
                        }
                    }
                    Text(record.identityConfirmed ? (plant?.name ?? "未命名植物") : "待确认植物")
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
                    Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(PQColor.mutedInk)
                    Label(
                        record.locationName.isEmpty ? "地点未填写" : record.locationName,
                        systemImage: "mappin.and.ellipse"
                    )
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
                    Label(record.source.title, systemImage: record.source.symbol)
                        .font(.caption2.bold())
                        .foregroundStyle(PQColor.moss)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.forest)
            }
            .paperCard(padding: 12)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("observation-record-card")
    }

    private var plant: PlantProfile? {
        SampleContent.plants.first { $0.id == record.hypothesisPlantID }
    }

}

private struct ObservationThumbnail: View {
    let photoPath: String?
    let plant: PlantProfile?
    let size: CGFloat
    let accessibilityLabel: String
    let accessibilityIdentifier: String

    var body: some View {
        ZStack {
            if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let plant {
                PlantArtwork(plant: plant)
            } else {
                PQColor.sprout.opacity(0.14)
                Image(systemName: "leaf.fill")
                    .font(.title3)
                    .foregroundStyle(PQColor.moss)
            }
        }
        .frame(width: size, height: size)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

private struct SeasonBadge: View {
    let season: ObservationSeason
    let isSelected: Bool

    var body: some View {
        Label(season.fullTitle, systemImage: season.symbol)
            .font(.caption2.bold())
            .foregroundStyle(isSelected ? Color.white : season.accent)
            .padding(.horizontal, 9)
            .frame(minHeight: 28)
            .background(
                isSelected ? season.accent : season.accent.opacity(0.11),
                in: Capsule()
            )
    }
}

private extension ObservationSeason {
    var accent: Color {
        switch self {
        case .spring: PQColor.moss
        case .summer: PQColor.sky
        case .autumn: PQColor.terracotta
        case .winter: PQColor.iris
        }
    }
}

struct PlantObservationDetailView: View {
    private let initialRecord: PlantObservationRecord
    let records: [PlantObservationRecord]
    let onRevisit: (PlantObservationRecord) -> Void
    let onDelete: (PlantObservationRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDeletion = false
    @State private var selectedRecordID: String

    init(
        record: PlantObservationRecord,
        records: [PlantObservationRecord],
        onRevisit: @escaping (PlantObservationRecord) -> Void,
        onDelete: @escaping (PlantObservationRecord) -> Void
    ) {
        initialRecord = record
        self.records = records.isEmpty ? [record] : records
        self.onRevisit = onRevisit
        self.onDelete = onDelete
        _selectedRecordID = State(initialValue: record.id)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        hero
                        seasonTimeline
                        if previousRecord != nil {
                            seasonalComparison
                        }
                        HStack {
                            Label(record.source.title, systemImage: record.source.symbol)
                            Spacer()
                            Label(
                                record.createdAt.formatted(date: .abbreviated, time: .shortened),
                                systemImage: "calendar"
                            )
                        }
                        .font(.caption.bold())
                        .foregroundStyle(PQColor.moss)

                        detailSection(title: "地点", symbol: "mappin.and.ellipse") {
                            Text(record.locationName.isEmpty ? "地点未填写" : record.locationName)
                        }

                        let applicableMarkers = record.recordedPhenologyMarkers.filter {
                            $0.isApplicable(to: plant)
                        }
                        if !applicableMarkers.isEmpty {
                            detailSection(title: "季节印记", symbol: record.season.symbol) {
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 96), spacing: 7)],
                                    alignment: .leading,
                                    spacing: 7
                                ) {
                                    ForEach(applicableMarkers) { marker in
                                        Label(marker.title, systemImage: marker.symbol)
                                            .font(.caption.bold())
                                            .foregroundStyle(record.season.accent)
                                            .padding(.horizontal, 10)
                                            .frame(minHeight: 34)
                                            .background(
                                                record.season.accent.opacity(0.10),
                                                in: Capsule()
                                            )
                                    }
                                }
                            }
                        }

                        if !record.recordedFindings.isEmpty {
                            detailSection(title: "当次发现", symbol: "eye.circle.fill") {
                                LazyVGrid(
                                    columns: [GridItem(.adaptive(minimum: 132), spacing: 7)],
                                    alignment: .leading,
                                    spacing: 7
                                ) {
                                    ForEach(record.recordedFindings) { finding in
                                        Label(finding.title, systemImage: finding.symbol)
                                            .font(.caption.bold())
                                            .foregroundStyle(PQColor.forest)
                                            .padding(.horizontal, 10)
                                            .frame(minHeight: 34)
                                            .background(
                                                PQColor.sprout.opacity(0.10),
                                                in: Capsule()
                                            )
                                    }
                                }
                            }
                        }

                        detailSection(title: "我看到的特征", symbol: "eye.fill") {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(traitPairs, id: \.0) { title, value in
                                    HStack(alignment: .top) {
                                        Text(title).fontWeight(.bold)
                                        Spacer(minLength: 12)
                                        Text(value).multilineTextAlignment(.trailing)
                                    }
                                }
                            }
                        }

                        detailSection(title: "现场笔记", symbol: "text.bubble.fill") {
                            Text(record.note.isEmpty ? "这次没有补充笔记。" : record.note)
                        }

                        if let lens = record.observationLens {
                            detailSection(title: "AR 观察镜片", symbol: "arkit") {
                                Text("\(lens.title)：\(lens.purpose)")
                            }
                        }

                        Button {
                            dismiss()
                            onRevisit(record)
                        } label: {
                            Label("记录下一次变化", systemImage: "clock.arrow.circlepath")
                        }
                        .buttonStyle(PrimaryActionButtonStyle())

                        Button(role: .destructive) {
                            confirmsDeletion = true
                        } label: {
                            Label("删除这条观察", systemImage: "trash")
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                    }
                    .frame(maxWidth: PQLayout.contentMaxWidth)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, PQLayout.screenPadding)
                    .padding(.bottom, PQSpacing.xl)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .alert("删除这条观察？", isPresented: $confirmsDeletion) {
                Button("删除", role: .destructive) {
                    dismiss()
                    onDelete(record)
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("记录会从本机移除；照片文件不会出现在其他观察中。")
            }
        }
    }

    private var orderedRecords: [PlantObservationRecord] {
        records.sorted { $0.createdAt < $1.createdAt }
    }

    private var record: PlantObservationRecord {
        orderedRecords.first { $0.id == selectedRecordID }
            ?? orderedRecords.last
            ?? initialRecord
    }

    private var previousRecord: PlantObservationRecord? {
        guard let index = orderedRecords.firstIndex(where: { $0.id == record.id }), index > 0 else {
            return nil
        }
        return orderedRecords[index - 1]
    }

    private var plant: PlantProfile? {
        SampleContent.plants.first { $0.id == record.hypothesisPlantID }
    }

    private var identityIsConfirmed: Bool {
        orderedRecords.contains { $0.identityConfirmed }
    }

    private var seasonTimeline: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("季节时间线")
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                    Text("\(orderedRecords.count) 次观察")
                        .font(.caption)
                        .foregroundStyle(PQColor.mutedInk)
                }
                Spacer()
                SeasonBadge(season: record.season, isSelected: true)
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(minimum: 0), spacing: 7),
                    GridItem(.flexible(minimum: 0), spacing: 7),
                    GridItem(.flexible(minimum: 0), spacing: 7),
                    GridItem(.flexible(minimum: 0), spacing: 7)
                ],
                spacing: 7
            ) {
                ForEach(ObservationSeason.allCases) { season in
                    let seasonRecords = records(in: season)
                    let isSelected = record.season == season
                    Button {
                        guard let latest = seasonRecords.last else { return }
                        withAnimation(PQMotion.selection) {
                            selectedRecordID = latest.id
                        }
                        HapticFeedback.selection()
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: season.symbol)
                                .font(.body.bold())
                            Text(season.title)
                                .font(.caption.bold())
                            Text(seasonRecords.isEmpty ? "—" : "\(seasonRecords.count)")
                                .font(.caption2.monospacedDigit())
                        }
                        .foregroundStyle(
                            isSelected
                                ? Color.white
                                : seasonRecords.isEmpty ? PQColor.mutedInk.opacity(0.48) : season.accent
                        )
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .background(
                            isSelected
                                ? season.accent
                                : season.accent.opacity(seasonRecords.isEmpty ? 0.04 : 0.10),
                            in: RoundedRectangle(cornerRadius: 17, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(seasonRecords.isEmpty)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(season.fullTitle)
                    .accessibilityValue(
                        seasonRecords.isEmpty ? "暂无记录" : "\(seasonRecords.count) 次观察"
                    )
                    .accessibilityHint(seasonRecords.isEmpty ? "" : "切换到\(season.fullTitle)记录")
                    .accessibilityIdentifier("observation-season-\(season.rawValue)")
                }
            }

            let sameSeasonRecords = records(in: record.season)
            if sameSeasonRecords.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(sameSeasonRecords) { item in
                            Button {
                                withAnimation(PQMotion.selection) {
                                    selectedRecordID = item.id
                                }
                            } label: {
                                Text(item.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption2.bold())
                                    .foregroundStyle(
                                        item.id == record.id ? Color.white : PQColor.forest
                                    )
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: 32)
                                    .background(
                                        item.id == record.id
                                            ? PQColor.forestSolid
                                            : PQColor.sprout.opacity(0.10),
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .paperCard()
    }

    private var seasonalComparison: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("与上次相比", systemImage: "square.split.2x1")
                .font(.headline)
                .foregroundStyle(PQColor.ink)

            if let previousRecord {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(minimum: 0), spacing: 9),
                        GridItem(.flexible(minimum: 0), spacing: 9)
                    ],
                    spacing: 9
                ) {
                    comparisonSnapshot(previousRecord, label: "上次")
                    comparisonSnapshot(record, label: "本次")
                }

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(addedPhenologyMarkers) { marker in
                        comparisonChangeRow(
                            symbol: "plus.circle.fill",
                            text: "本次记录：\(marker.title)",
                            color: record.season.accent
                        )
                    }
                    ForEach(missingPhenologyMarkers) { marker in
                        comparisonChangeRow(
                            symbol: "minus.circle",
                            text: "本次未记录：\(marker.title)",
                            color: PQColor.mutedInk
                        )
                    }
                    ForEach(Array(changedTraits.enumerated()), id: \.offset) { _, change in
                        comparisonChangeRow(
                            symbol: "arrow.triangle.2.circlepath",
                            text: "\(change.title)：\(change.before) → \(change.after)",
                            color: PQColor.sky
                        )
                    }
                    ForEach(addedFindings) { finding in
                        comparisonChangeRow(
                            symbol: finding.symbol,
                            text: "本次发现：\(finding.title)",
                            color: PQColor.terracotta
                        )
                    }

                    if addedPhenologyMarkers.isEmpty,
                       missingPhenologyMarkers.isEmpty,
                       changedTraits.isEmpty,
                       addedFindings.isEmpty {
                        comparisonChangeRow(
                            symbol: "equal.circle",
                            text: "两次记录暂未显示明确变化",
                            color: PQColor.moss
                        )
                    }
                }
            }
        }
        .paperCard()
    }

    private func records(in season: ObservationSeason) -> [PlantObservationRecord] {
        orderedRecords.filter { $0.season == season }
    }

    private var addedPhenologyMarkers: [PlantPhenologyMarker] {
        guard let previousRecord else { return [] }
        let previous = Set(applicableMarkers(for: previousRecord))
        return applicableMarkers(for: record).filter { !previous.contains($0) }
    }

    private var missingPhenologyMarkers: [PlantPhenologyMarker] {
        guard let previousRecord else { return [] }
        let current = Set(applicableMarkers(for: record))
        return applicableMarkers(for: previousRecord).filter { !current.contains($0) }
    }

    private func applicableMarkers(for record: PlantObservationRecord) -> [PlantPhenologyMarker] {
        record.recordedPhenologyMarkers.filter { $0.isApplicable(to: plant) }
    }

    private var changedTraits: [(title: String, before: String, after: String)] {
        guard let previousRecord else { return [] }
        return PlantRecognitionTrait.allCases.compactMap { trait in
            guard
                let before = previousRecord.traitObservations[trait.rawValue],
                let after = record.traitObservations[trait.rawValue],
                before != after
            else { return nil }
            return (trait.title, before, after)
        }
    }

    private var addedFindings: [PlantObservationFinding] {
        guard let previousRecord else { return [] }
        let previous = Set(previousRecord.recordedFindings)
        return record.recordedFindings.filter { !previous.contains($0) }
    }

    private func comparisonSnapshot(
        _ item: PlantObservationRecord,
        label: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Group {
                if let path = item.photoPath, let image = UIImage(contentsOfFile: path) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let itemPlant = SampleContent.plants.first(where: {
                    $0.id == item.hypothesisPlantID
                }) {
                    PlantArtwork(plant: itemPlant)
                } else {
                    PQColor.sprout.opacity(0.12)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 0)
            .frame(height: 92)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))

            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(item.season.accent)
            Text(item.createdAt.formatted(date: .abbreviated, time: .omitted))
                .font(.caption2)
                .foregroundStyle(PQColor.mutedInk)
                .lineLimit(1)
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private func comparisonChangeRow(symbol: String, text: String, color: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 18)
            Text(text)
                .font(.caption)
                .foregroundStyle(PQColor.ink)
            Spacer(minLength: 0)
        }
    }

    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let photoPath = record.photoPath, let image = UIImage(contentsOfFile: photoPath) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if let plant {
                    PlantArtwork(plant: plant)
                } else {
                    PQColor.forestSolid
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .clipped()

            LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                Text("我的暂时假设")
                    .font(.caption.bold())
                    .foregroundStyle(PQColor.sunlight)
                Text(identityIsConfirmed ? (plant?.name ?? "未命名植物") : "待确认植物")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text(
                    identityIsConfirmed
                        ? "身份已确认，继续补全它的习性"
                        : "这次只是现场记录，身份仍待确认"
                )
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .padding(PQSpacing.lg)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28))
    }

    private var traitPairs: [(String, String)] {
        PlantRecognitionTrait.allCases.compactMap { trait in
            record.traitObservations[trait.rawValue].map { (trait.title, $0) }
        }
    }

    private func detailSection<Content: View>(
        title: String,
        symbol: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(PQColor.ink)
            content()
                .font(.subheadline)
                .foregroundStyle(PQColor.mutedInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard()
    }
}
