import SwiftUI
import UIKit

struct PlantObservationFlowView: View {
    private enum Stage {
        case chooseMethod
        case capture
        case identify
        case annotate
    }

    let revisitRecord: PlantObservationRecord?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var stage: Stage = .chooseMethod
    @State private var source: PlantObservationSource = .notesOnly
    @State private var observationID = UUID().uuidString
    @State private var photoPath: String?
    @State private var selectedPlantID: String?
    @State private var traitObservations: [String: String] = [:]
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

    init(revisitRecord: PlantObservationRecord? = nil) {
        self.revisitRecord = revisitRecord
        _selectedPlantID = State(initialValue: revisitRecord?.hypothesisPlantID)
        _locationName = State(
            initialValue: revisitRecord.flatMap {
                $0.locationName.isEmpty ? nil : $0.locationName
            } ?? "校园内"
        )
    }

    var body: some View {
        ZStack {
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
        .animation(
            PQMotion.respectingReduceMotion(reduceMotion, preferred: PQMotion.page),
            value: stage
        )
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
    }

    private var methodPicker: some View {
        NavigationStack {
            ZStack {
                PaperBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: PQSpacing.lg) {
                        PlantQuestPageIntro(
                            title: revisitRecord == nil ? "记录一株植物" : "再次看看它",
                            subtitle: revisitRecord == nil
                                ? "这不是任务。把今天看到的特征留下来，以后再回来比较。"
                                : "从相同位置重新观察，看看它与上次相比发生了什么。",
                            symbol: "camera.macro",
                            accent: PQColor.moss,
                            kicker: revisitRecord == nil ? "自由观察" : "植物复访"
                        )

                        if let revisitRecord {
                            revisitContextCard(revisitRecord)
                        }

                        PlantQuestSectionHeading(
                            title: "怎么开始？",
                            subtitle: "方式不同，后面的特征记录完全一致"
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
                                subtitle: "使用真实相机保存整株或局部细节",
                                symbol: "camera.fill",
                                accent: PQColor.sky,
                                isPrimary: !ARInvestigationView.isSupported
                            ) {
                                prepareLiveCapture(.camera)
                            }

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

                        Label(
                            "自由观察不会出现示例照片，也不会直接替你确认植物名称。",
                            systemImage: "hand.raised.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PQColor.mutedInk)
                        .padding(.horizontal, 4)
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
                stage = .chooseMethod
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
                    plants: Array(SampleContent.plants.prefix(8)),
                    selectedPlantID: selectedPlantID,
                    observations: traitObservations,
                    photoPath: photoPath,
                    showsDemoPhoto: false,
                    onSelectPlant: { selectedPlantID = $0 },
                    onRecordTrait: { trait, value in
                        traitObservations[trait.rawValue] = value
                    },
                    onContinue: { stage = .annotate }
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
                            Label("我还注意到", systemImage: "text.bubble.fill")
                                .font(.headline)
                                .foregroundStyle(PQColor.ink)
                            TextField(
                                "气味、树皮、花果、周围环境，或你还不确定的地方……",
                                text: $note,
                                axis: .vertical
                            )
                            .lineLimit(4...7)
                            .textFieldStyle(.plain)
                            .padding(14)
                            .background(PQColor.parchment, in: RoundedRectangle(cornerRadius: 16))
                        }

                        Label(
                            "保存的是你的观察与暂时假设，不是系统替你宣布的答案。",
                            systemImage: "checkmark.message.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(PQColor.moss)
                    }
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
                    .padding(PQSpacing.md)
                    .padding(.bottom, 110)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: saveObservation) {
                    Label("保存这次观察", systemImage: "tray.and.arrow.down.fill")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .padding(.horizontal, PQSpacing.md)
                .padding(.vertical, 12)
                .background(.ultraThinMaterial)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("上一步") { stage = .identify }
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
                observationThumbnail
                    .frame(width: 82, height: 82)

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
                ForEach(recordedTraitPairs, id: \.0) { title, value in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.caption2.bold())
                            .foregroundStyle(PQColor.moss)
                        Text(value)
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
    }

    private var observationBackdrop: some View {
        Group {
            if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .overlay(.black.opacity(0.24))
                    .ignoresSafeArea()
            } else {
                PaperBackground()
            }
        }
    }

    private func observationTopBar(title: String, subtitle: String) -> some View {
        HStack(spacing: 10) {
            Button { stage = source == .notesOnly ? .chooseMethod : .capture } label: {
                Image(systemName: "chevron.left")
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.34), in: Circle())
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline.bold())
                Text(subtitle).font(.caption).opacity(0.78)
            }
            Spacer()
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
                    .background(.black.opacity(0.34), in: Circle())
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, PQSpacing.md)
        .safeAreaPadding(.top, 8)
    }

    private var observationThumbnail: some View {
        Group {
            if let photoPath, let image = UIImage(contentsOfFile: photoPath) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else if let selectedPlant {
                PlantArtwork(plant: selectedPlant)
            } else {
                ZStack {
                    PQColor.sprout.opacity(0.14)
                    Image(systemName: "leaf.fill")
                        .font(.title)
                        .foregroundStyle(PQColor.moss)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private var selectedPlant: PlantProfile? {
        guard let selectedPlantID else { return nil }
        return SampleContent.plants.first { $0.id == selectedPlantID }
    }

    private var recordedTraitPairs: [(String, String)] {
        [
            PlantRecognitionTrait.leafShape,
            .leafMargin,
            .leafArrangement,
            .leafVein
        ].compactMap { trait in
            traitObservations[trait.rawValue].map { (trait.title, $0) }
        }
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
        stage = .capture
    }

    private func beginNotesOnly() {
        source = .notesOnly
        photoPath = nil
        stage = .identify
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
            stage = .identify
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
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            locationName: locationName.trimmingCharacters(in: .whitespacesAndNewlines),
            photoPath: photoPath,
            observationLens: source == .augmentedReality ? selectedLens : nil,
            revisitOfID: revisitRecord?.id
        )
        appState.savePlantObservation(record)
        HapticFeedback.investigationCompleted()
        dismiss()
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
        }
        .buttonStyle(.plain)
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
                recordThumbnail
                    .frame(width: 84, height: 84)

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
    }

    private var plant: PlantProfile? {
        SampleContent.plants.first { $0.id == record.hypothesisPlantID }
    }

    private var recordThumbnail: some View {
        Group {
            if let photoPath = record.photoPath, let image = UIImage(contentsOfFile: photoPath) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if let plant {
                PlantArtwork(plant: plant)
            } else {
                ZStack {
                    PQColor.sprout.opacity(0.14)
                    Image(systemName: "leaf.fill").foregroundStyle(PQColor.moss)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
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
