import PhotosUI
import SwiftUI
import UIKit

struct PlantObservationFlowView: View {
    private enum Stage: Equatable {
        case chooseMethod
        case capture
        case identify
        case annotate
    }

    let revisitRecord: PlantObservationRecord?
    private let initialPhotoImageName: String?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var edgeSwipeDistance: CGFloat = 0

    @State private var stage: Stage = .chooseMethod
    @State private var transitionEdge: Edge = .trailing
    @State private var source: PlantObservationSource = .notesOnly
    @State private var observationID = UUID().uuidString
    @State private var photoPath: String?
    @State private var selectedPlantID: String?
    @State private var traitObservations: [String: String] = [:]
    @State private var selectedEvidenceTraits: Set<String> = []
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
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var isImportingPhoto = false

    init(
        revisitRecord: PlantObservationRecord? = nil,
        initialPhotoImageName: String? = nil
    ) {
        self.revisitRecord = revisitRecord
        self.initialPhotoImageName = initialPhotoImageName
        _selectedPlantID = State(initialValue: revisitRecord?.hypothesisPlantID)
        _locationName = State(
            initialValue: revisitRecord.flatMap {
                $0.locationName.isEmpty ? nil : $0.locationName
            } ?? "校园内"
        )
    }

    var body: some View {
        ZStack {
            PQColor.canvas.ignoresSafeArea()
            stageContent
                .id(stage)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: transitionEdge)
                            .combined(with: .opacity),
                        removal: .identity
                    )
                )
                .zIndex(1)
        }
        .overlay(alignment: .leading) { edgeBackIndicator }
        .simultaneousGesture(edgeBackGesture)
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
    private var stageContent: some View {
        switch stage {
        case .chooseMethod:
            methodPicker
        case .capture:
            captureStage
        case .identify:
            identificationStage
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
        case .annotate:
            .identify
        }
    }

    private var edgeBackGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .updating($edgeSwipeDistance) { value, state, _ in
                guard
                    previousStage != nil,
                    value.startLocation.x <= 30,
                    value.translation.width > 0,
                    abs(value.translation.height) < value.translation.width
                else { return }
                state = min(value.translation.width, 104)
            }
            .onEnded { value in
                guard
                    let previousStage,
                    value.startLocation.x <= 30,
                    value.translation.width > 74,
                    abs(value.translation.height) < value.translation.width * 0.7
                else { return }
                HapticFeedback.selection()
                navigate(to: previousStage, from: .leading)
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
                preferred: PQMotion.page
            )
        ) {
            stage = destination
        }
    }

    private var methodPicker: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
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
                observationTopBar(title: "记录可见特征", subtitle: "先提出假设，再逐项核对")
                Spacer()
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
                    onContinue: { navigate(to: .annotate, from: .trailing) }
                )
                .frame(maxHeight: 590)
                .padding(.horizontal, PQSpacing.md)
                .padding(.bottom, 12)
                Spacer(minLength: 0)
            }
        }
    }

    private var annotationStage: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: "把今天留给以后",
                            subtitle: "写下地点和仍然不确定的地方，下一次复访才有可比较的起点。",
                            symbol: "bookmark.fill",
                            accent: PQColor.terracotta,
                            kicker: "观察记录"
                        )

                        observationSummary

                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("拼出判断依据", systemImage: "link")
                                    .font(.headline)
                                    .foregroundStyle(PQColor.ink)
                                Spacer()
                                Text("\(selectedEvidenceTraits.count) / 2")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(PQColor.forest)
                            }

                            Text("选两条最能支持当前假设的观察")
                                .font(.caption)
                                .foregroundStyle(PQColor.mutedInk)

                            LazyVGrid(
                                columns: [GridItem(.flexible()), GridItem(.flexible())],
                                spacing: 8
                            ) {
                                ForEach(recordedTraitPairs, id: \.key) { evidence in
                                    let isSelected = selectedEvidenceTraits.contains(evidence.key)
                                    Button {
                                        toggleEvidence(evidence.key)
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(
                                                systemName: isSelected
                                                    ? "checkmark.circle.fill"
                                                    : "circle"
                                            )
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(evidence.title)
                                                    .font(.caption2.bold())
                                                Text(evidence.value)
                                                    .font(.caption2)
                                                    .lineLimit(2)
                                            }
                                            Spacer(minLength: 0)
                                            if let order = evidenceSelectionOrder(evidence.key) {
                                                Text("\(order)")
                                                    .font(.caption2.bold().monospacedDigit())
                                                    .foregroundStyle(PQColor.deepCanopy)
                                                    .frame(width: 22, height: 22)
                                                    .background(PQColor.leafAccent, in: Circle())
                                                    .transition(.scale.combined(with: .opacity))
                                            }
                                        }
                                        .foregroundStyle(
                                            isSelected
                                                ? Color.white
                                                : PQColor.forest
                                        )
                                        .padding(10)
                                        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                                        .background {
                                            Group {
                                                if isSelected {
                                                    LinearGradient(
                                                        colors: [PQColor.forestSolid, PQColor.mossSolid],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                } else {
                                                    LinearGradient(
                                                        colors: [PQColor.sageSurface, PQColor.parchment],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                }
                                            }
                                            .clipShape(RoundedRectangle(cornerRadius: 14))
                                        }
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 14)
                                                .stroke(
                                                    isSelected
                                                        ? PQColor.leafAccent.opacity(0.72)
                                                        : PQColor.forest.opacity(0.10),
                                                    lineWidth: isSelected ? 1.5 : 1
                                                )
                                        }
                                    }
                                    .buttonStyle(EvidenceChoiceButtonStyle(isSelected: isSelected))
                                    .accessibilityLabel("用\(evidence.title)：\(evidence.value)作为判断依据")
                                    .accessibilityAddTraits(
                                        isSelected ? .isSelected : []
                                    )
                                }
                            }
                        }
                        .paperCard()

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
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, 110)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: saveObservation) {
                    Label(
                        canSaveObservation ? "收录这次发现" : "选择两条依据",
                        systemImage: canSaveObservation ? "leaf.fill" : "link"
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
                    Button("上一步") { navigate(to: .identify, from: .leading) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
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
        [
            PlantRecognitionTrait.leafShape,
            .leafMargin,
            .leafArrangement,
            .leafVein
        ].compactMap { trait in
            traitObservations[trait.rawValue].map { (trait.rawValue, trait.title, $0) }
        }
    }

    private var canSaveObservation: Bool {
        selectedPlantID != nil
            && recordedTraitPairs.count >= 4
            && selectedEvidenceTraits.count >= 2
    }

    private func toggleEvidence(_ key: String) {
        withAnimation(PQMotion.selection) {
            if selectedEvidenceTraits.contains(key) {
                selectedEvidenceTraits.remove(key)
            } else if selectedEvidenceTraits.count < 2 {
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
        let record = PlantObservationRecord(
            id: observationID,
            source: source,
            hypothesisPlantID: selectedPlantID,
            traitObservations: traitObservations,
            note: observationReasoningNote,
            locationName: locationName.trimmingCharacters(in: .whitespacesAndNewlines),
            photoPath: photoPath,
            observationLens: source == .augmentedReality ? selectedLens : nil,
            revisitOfID: revisitRecord?.id
        )
        appState.savePlantObservation(record)
        HapticFeedback.investigationCompleted()
        dismiss()
    }

    private var observationReasoningNote: String {
        let evidence = recordedTraitPairs
            .filter { selectedEvidenceTraits.contains($0.key) }
            .map { "\($0.title)：\($0.value)" }
            .joined(separator: "；")
        let extra = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return extra.isEmpty ? evidence : "\(evidence)。补充：\(extra)"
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
                Text("这次仍需重新观察，不会自动复制旧答案。")
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }
            Spacer(minLength: 0)
        }
        .paperCard()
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
    let onOpen: () -> Void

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
                    Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2.bold())
                        .foregroundStyle(PQColor.terracotta)
                    Text(plant?.name ?? "未命名植物")
                        .font(.title3.bold())
                        .foregroundStyle(PQColor.ink)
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

struct PlantObservationDetailView: View {
    let record: PlantObservationRecord
    let onRevisit: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDeletion = false

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        hero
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
                            onRevisit()
                        } label: {
                            Label("再次观察这株植物", systemImage: "clock.arrow.circlepath")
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
                    .padding(PQSpacing.md)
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
                    onDelete()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("记录会从本机移除；照片文件不会出现在其他观察中。")
            }
        }
    }

    private var plant: PlantProfile? {
        SampleContent.plants.first { $0.id == record.hypothesisPlantID }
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
                Text(plant?.name ?? "未命名植物")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text("观察记录，不是自动识别结论")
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
