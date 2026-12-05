import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

private enum V6ExploreStep {
    case introduction, camera, crop, checking, initialConfirmation, result, reward, insufficient, blurred, notPlant, pending
}

struct V6ExploreView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var camera = V6Camera()
    @StateObject private var plantLocation = V6PlantLocationService()
    @State private var step: V6ExploreStep = .introduction
    @State private var goesForward = true
    @State private var isExample = false
    @State private var capturedImage: UIImage?
    @State private var photoOrigin: V6PhotoOrigin = .camera
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showsPhotoPicker = false
    @State private var photoImportTask: Task<Void, Never>?
    @State private var importingPhoto = false
    @State private var photoImportID = UUID()
    @State private var importedLibraryImage: UIImage?
    @State private var crop = CGRect(x: 0.17, y: 0.15, width: 0.66, height: 0.7)
    @State private var isNaming = false
    @State private var archiveName = "银杏示例"
    @State private var archiveLocation = "示例位置 · 校门右侧"
    @State private var didRewardThisFlow = false
    @State private var cropIsEditing = false
    @State private var automaticCropID: UUID?
    @State private var hasSuggestedCrop = false
    @State private var cropAnalysis: V6SmartPhotoCrop.Analysis?
    @State private var errorMessage: String?
    @State private var initialized = false
    @State private var draftPhoto: V6ObservationPhoto?
    @State private var recognitionTask: Task<Void, Never>?
    @State private var photoSessionID = UUID()
    @State private var confirmsExit = false
    @State private var photoSessionClosed = false
    @State private var recognitionGroupID = UUID()
    @State private var evidencePhotos: [V6ObservationPhoto] = []
    @State private var evidenceRound = 0
    /// The recognizer used every supplement round, or the child chose to stop.
    /// Asking for more evidence would only return the same pending result.
    @State private var evidenceExhausted = false
    @State private var evidencePrompt = "再拍一张叶片局部，让完整叶片和叶脉留在画面里。"
    @State private var asksDescription = false
    @State private var observationNote = ""
    @State private var qualityIssue: V6PhotoQualityIssue = .blurry
    @State private var isRetakingExampleLeaf = false
    @State private var exampleLeafWasRetaken = false
    @State private var confirmedPlant: V6ConfirmedPlant?
    @State private var initialStateDraft: V6InitialPlantState?
    @State private var savingInitialState = false
    @State private var pendingLocationFix: V6PlantLocationFix?
    @State private var receipt: V6RecognitionReceipt?
    @State private var rewardArtworkVisible = false
    @State private var rewardDetailsVisible = false

    private let recognizer: any V6PlantRecognizing
    private let onClose: (() -> Void)?
    private let onGarden: (() -> Void)?
    private let onArchive: ((UUID) -> Void)?
    private let onTwin: ((UUID) -> Void)?
    private let pendingPhotoID: UUID?
    private let ink = Color(red: 16 / 255, green: 61 / 255, blue: 75 / 255)
    private let muted = Color(red: 76 / 255, green: 108 / 255, blue: 114 / 255)
    private let coral = Color(red: 1, green: 107 / 255, blue: 80 / 255)
    private let cream = Color(red: 1, green: 249 / 255, blue: 237 / 255)

    init(recognizer: any V6PlantRecognizing = V6CoreMLRecognizer.shared, pendingPhotoID: UUID? = nil,
         onClose: (() -> Void)? = nil, onGarden: (() -> Void)? = nil,
         onArchive: ((UUID) -> Void)? = nil, onTwin: ((UUID) -> Void)? = nil) {
        self.recognizer = recognizer
        self.onClose = onClose
        self.onGarden = onGarden
        self.onArchive = onArchive
        self.onTwin = onTwin
        self.pendingPhotoID = pendingPhotoID
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                Group {
                switch step {
                case .introduction: introductionPage(size: size)
                case .camera:
                    if isExample && evidenceRound > 0 { exampleLeafCameraPage(size: size) }
                    else { cameraPage(size: size) }
                case .crop: cropPage(size: size)
                case .checking:
                    V6RecognitionLoadingView(photo: imageCard(height: 220), onExit: close)
                case .initialConfirmation:
                    if let result = confirmedPlant, let draft = initialStateDraft {
                        V6InitialPlantConfirmationView(result: result,
                            draft: Binding(get: { initialStateDraft ?? draft }, set: { initialStateDraft = $0 }),
                            saving: savingInitialState, locationText: $archiveLocation,
                            locating: plantLocation.locating, locationMessage: plantLocation.message,
                            onBack: goBack, onConfirm: confirmInitialState,
                            onLocate: { Task { await locateCurrentPlant() } })
                    }
                case .result: resultPage(size: size)
                case .reward: rewardPage(size: size)
                case .insufficient: evidencePage(size: size)
                case .blurred:
                    if isExample && evidenceRound > 0 { retakePage(size: size) }
                    else {
                        issuePage(title: "这张需要重拍", headline: "把植物拍得更清楚",
                                  detail: qualityIssue.guidance, action: "重新拍照", size: size)
                    }
                case .notPlant: issuePage(title: "重新取景", headline: "这次没拍到植物",
                                          detail: "换一个目标，尽量让整株植物出现在取景框里。",
                                          action: "重新打开相机", size: size)
                case .pending: pendingPage(size: size)
                }
                }
                .frame(width: size.width, height: size.height)
                .id(step)
                .transition(V6Motion.pageTransition(forward: goesForward, reduceMotion: reduceMotion))
            }
            .clipped()
            .overlay(alignment: .bottom) {
                if step == .insufficient || (step == .blurred && isExample && evidenceRound > 0) {
                    // The page transition is clipped to the content area. Fill
                    // the home-indicator area outside that clip as well.
                    cream.frame(height: geometry.safeAreaInsets.bottom)
                        .offset(y: geometry.safeAreaInsets.bottom)
                        .allowsHitTesting(false)
                }
            }
        }
        .background {
            (step == .camera ? Color(red: 6 / 255, green: 30 / 255, blue: 35 / 255) : cream).ignoresSafeArea()
            // Keep the live preview outside the clipped page transition, so
            // it also covers the status bar and home-indicator safe areas.
            if step == .camera && !(isExample && evidenceRound > 0) {
                GeometryReader { viewport in
                    ZStack {
                        if camera.authorization == .authorized && camera.errorMessage == nil {
                            V6CameraPreview(session: camera.session)
                                .frame(width: viewport.size.width, height: viewport.size.height).clipped()
                        }
                        LinearGradient(colors: [.black.opacity(0.6), .clear, .black.opacity(0.75)],
                                       startPoint: .top, endPoint: .bottom)
                    }
                }.ignoresSafeArea().allowsHitTesting(false)
            }
            if isExample && evidenceRound > 0 && (step == .camera || step == .blurred) {
                GeometryReader { viewport in
                    retakeBackground.resizable().scaledToFill()
                        .frame(width: viewport.size.width, height: viewport.size.height).clipped()
                        .overlay {
                            LinearGradient(colors: [.black.opacity(0.57), .clear, .black.opacity(0.64)],
                                           startPoint: .top, endPoint: .bottom)
                        }
                }.ignoresSafeArea()
            }
            if step == .insufficient, let capturedImage {
                GeometryReader { viewport in
                    Image(uiImage: capturedImage).resizable().scaledToFill()
                        .frame(width: viewport.size.width, height: viewport.size.height).clipped()
                        .overlay(.black.opacity(0.12))
                }.ignoresSafeArea()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task(id: step) {
            guard step == .initialConfirmation, !isExample, initialStateDraft != nil, pendingLocationFix == nil else { return }
            await locateCurrentPlant()
        }
        .task(id: automaticCropID) {
            guard let request = automaticCropID, let capturedImage, step == .crop else { return }
            let analysis = await V6SmartPhotoCrop.analyze(capturedImage)
            guard !Task.isCancelled, automaticCropID == request, step == .crop, !cropIsEditing else { return }
            cropAnalysis = analysis
            if let suggestion = analysis?.suggestedCrop {
                crop = suggestion
                hasSuggestedCrop = true
            }
            automaticCropID = nil
        }
        .navigationBarBackButtonHidden(true)
        .v6SwipeBack(enabled: !cropIsEditing, prefersNativePop: false) {
            if step == .checking { close() } else { goBack() }
        }
        .v6BackSwipeSurface(resetOn:step)
        .onAppear {
            if photoSessionClosed {
                photoSessionID = UUID(); photoSessionClosed = false
                evidencePhotos.removeAll { $0.imagePath.hasPrefix("PhotoDrafts/") }
                if draftPhoto?.imagePath.hasPrefix("PhotoDrafts/") == true { draftPhoto = nil }
                if step == .checking { step = .crop }
            }
            guard !initialized else {
                if !isExample && step == .camera { camera.activate() }
                return
            }
            initialized = true
            if let pendingPhotoID, let saved = store.current.pendingPhotos.first(where: { $0.id == pendingPhotoID }) {
                recognitionGroupID = saved.recognitionGroupID ?? saved.id
                evidencePhotos = store.current.pendingPhotos.filter {
                    saved.recognitionGroupID != nil ? $0.recognitionGroupID == saved.recognitionGroupID : $0.id == saved.id
                }.sorted { $0.capturedAt < $1.capturedAt }
                evidenceRound = min(evidencePhotos.map { $0.evidenceRound ?? 0 }.max() ?? 0, 2)
                capturedImage = store.photoURL(saved).flatMap { UIImage(contentsOfFile: $0.path) }
                draftPhoto = saved
                photoOrigin = saved.origin
                crop = saved.cropRect?.cgRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
                step = .pending
                return
            }
            isExample = !store.current.didCompleteGinkgoExample
        }
        .onDisappear {
            // The system photo picker can cover this screen. That is not an
            // abandoned exploration: retain the whole-plant evidence and drafts.
            if showsPhotoPicker { camera.stop(); return }
            photoImportTask?.cancel()
            importingPhoto = false
            recognitionTask?.cancel(); camera.stop()
            plantLocation.cancel()
            let files = store.photoFiles
            let session = photoSessionID
            photoSessionClosed = true
            Task { await V6PhotoStorage.discardSession(session, files: files) }
        }
        .confirmationDialog("探索尚未保存", isPresented: $confirmsExit, titleVisibility: .visible) {
            Button("保存待确认发现") { savePending(closeAfterSaving: true) }
            Button("放弃探索", role: .destructive) { finishClosing() }
            Button("继续探索", role: .cancel) { }
        } message: {
            Text("放弃会删除本次未保存的照片，已有档案和待确认记录会保留。")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !isExample, !showsPhotoPicker, !importingPhoto, case .camera = step {
                camera.activate()
            }
        }
        .onChange(of: showsPhotoPicker) { _, showing in
            if !showing {
                acceptLibraryImageIfReady()
                if selectedPhoto == nil, step == .camera, !isExample { camera.activate() }
            }
        }
        .onChange(of: camera.photo) { _, image in
            guard let image else { return }
            replaceCapturedPhoto(image, origin: .camera)
            crop = CGRect(x: 0, y: 0, width: 1, height: 1)
            camera.stop()
            go(to: .crop)
        }
        .photosPicker(isPresented: $showsPhotoPicker, selection: $selectedPhoto,
                      matching: .images, preferredItemEncoding: .compatible)
        .onChange(of: selectedPhoto) { _, selection in
            guard let selection else { return }
            loadLibraryPhoto(selection)
        }
        .overlay {
            if importingPhoto {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView("正在读取照片…").tint(ink).foregroundStyle(ink)
                        .padding(24).background(cream, in: RoundedRectangle(cornerRadius: 22))
                }
            }
        }
        .alert("探索暂时未完成", isPresented: Binding(get: { errorMessage != nil },
                                                   set: { if !$0 { errorMessage = nil } })) {
            Button("知道了", role: .cancel) { errorMessage = nil }
            if !isExample, draftPhoto != nil {
                Button("先保存照片") { savePending() }
            }
        } message: { Text(errorMessage ?? "") }
        .alert("给这株植物取名", isPresented: $isNaming) {
            TextField("名字", text: $archiveName)
            TextField("位置线索（仅自己可见）", text: $archiveLocation)
            Button("完成") { }
            Button("取消", role: .cancel) {}
        }
    }

    private func openPhotoLibrary() {
        // A fresh selection is essential: choosing the same asset again must
        // import it for this evidence round, rather than reuse an old task ID.
        selectedPhoto = nil
        importedLibraryImage = nil
        camera.stop()
        showsPhotoPicker = true
    }

    private func loadLibraryPhoto(_ item: PhotosPickerItem) {
        photoImportTask?.cancel()
        let request = UUID()
        photoImportID = request
        let round = evidenceRound
        importingPhoto = true
        photoImportTask = Task { @MainActor in
            defer { if photoImportID == request { importingPhoto = false } }
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation()
                guard photoImportID == request, evidenceRound == round, !photoSessionClosed else { return }
                importedLibraryImage = image
                acceptLibraryImageIfReady()
            } catch is CancellationError { return }
            catch {
                guard photoImportID == request, !Task.isCancelled else { return }
                errorMessage = "这张照片暂时打不开，请确认照片已下载到设备后重试，或再选一张。"
            }
        }
    }

    private func acceptLibraryImageIfReady() {
        guard !showsPhotoPicker, let image = importedLibraryImage else { return }
        importedLibraryImage = nil
        replaceCapturedPhoto(image, origin: .library)
        crop = CGRect(x: 0, y: 0, width: 1, height: 1)
        camera.stop()
        go(to: .crop)
    }

    private func introductionPage(size: CGSize) -> some View {
        let scale = size.width / 393
        return ScrollView {
            VStack(spacing: 0) {
                V6PageHeader(title: "拍照探索", onBack: close)

                V6CurrentCompanion(pose: .camera)
                    .frame(width: 145.76 * scale, height: 147.69 * scale)
                    .offset(x: 10 * scale)
                    .padding(.top, 34 * scale)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Text("认识身边的一株植物")
                        .font(.system(size: 24, weight: .bold)).foregroundStyle(ink)
                    Text("拍下它，留下你的发现")
                        .font(.system(size: 16)).foregroundStyle(muted)
                }
                .multilineTextAlignment(.center).padding(.horizontal, 24)
                .padding(.top, 15 * scale)

                introductionPath(scale: scale).padding(.top, 8 * scale)
                Spacer(minLength: 20 * scale)
                VStack(spacing: 20) {
                    Text("只观察和拍照，不需要采摘")
                        .font(.system(size: 12)).foregroundStyle(muted)
                    Button(action: beginExploration) {
                        Text("开始探索").font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(ink, in: RoundedRectangle(cornerRadius: 20))
                            .contentShape(RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(V6PressFeedbackStyle())
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
            .frame(minHeight: size.height)
        }
        .scrollIndicators(.hidden)
    }

    private func introductionPath(scale: CGFloat) -> some View {
        // Page 2's labels are separate from the original illustrated path.
        ZStack(alignment: .topLeading) {
            Image("V6ExploreGuidePath").resizable().scaledToFit()
                .frame(width: 357.94 * scale, height: 295.38 * scale)
                .offset(x: 22.14 * scale)
                .accessibilityHidden(true)
            introductionLabel("给它拍张照", width: 111, x: 155, y: 41.77, scale: scale)
            introductionLabel("圈出这位朋友", width: 96, x: 297, y: 148.77, scale: scale)
            introductionLabel("收进探索手帐", width: 147, x: 214, y: 241.77, scale: scale)
        }
        .frame(width: 393 * scale, height: 295.38 * scale, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第一步，给它拍张照。第二步，圈出这位朋友。第三步，收进探索手帐。")
    }

    private func introductionLabel(_ text: String, width: CGFloat, x: CGFloat, y: CGFloat,
                                   scale: CGFloat) -> some View {
        Text(text).font(.system(size: 14 * scale, weight: .bold)).foregroundStyle(ink)
            .frame(width: width * scale, alignment: .leading)
            .offset(x: x * scale, y: y * scale)
    }

    private func beginExploration() {
        if isExample {
            capturedImage = UIImage(named: "V6GinkgoExampleWhole")
            photoOrigin = .example
            crop = CGRect(x: 0.03, y: 0.03, width: 0.94, height: 0.94)
            go(to: .crop)
        } else {
            go(to: .camera)
            camera.activate()
        }
    }

    private func cameraPage(size: CGSize) -> some View {
        ZStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader("拍照探索", light: true)
                if camera.authorization == .notDetermined {
                    permissionCard
                        .frame(maxHeight: .infinity)
                } else if camera.authorization != .authorized || camera.errorMessage != nil {
                    permissionDeniedCard
                        .frame(maxHeight: .infinity)
                }
                if camera.authorization == .authorized && camera.errorMessage == nil {
                    HStack {
                        Text(evidenceRound == 0 ? "先拍整株" : "再拍叶片局部")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ink)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.white, in: Capsule())
                        Spacer()
                    }
                    .padding(.top, 48)
                    Text(evidenceRound == 0 ? "让枝干和叶片都留在画面里" : "让完整叶片和叶脉都留在画面里")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .padding(.top, 12)
                    RoundedRectangle(cornerRadius: 28)
                        .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
                        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 28))
                        .frame(maxWidth: .infinity)
                        .frame(height: min(size.height * 0.43, 361))
                        .padding(.horizontal, 12).padding(.top, 20)
                    Spacer()
                    Text(evidenceRound == 0 ? "站在原地拍，不摘叶也能认识它" : "靠近叶片拍摄，不要摘下它")
                        .font(.system(size: 12)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                    HStack(alignment: .bottom) {
                        Image(systemName: "bolt.slash.fill")
                            .font(.title2).frame(width: 56, height: 88)
                        Spacer()
                        Button { camera.capture() } label: {
                            Circle().fill(.white).frame(width: 70, height: 70)
                                .padding(9)
                                .overlay { Circle().stroke(.white, lineWidth: 3) }
                        }
                        .accessibilityLabel("拍照")
                        Spacer()
                        Button(action: openPhotoLibrary) {
                            VStack(spacing: 5) {
                                Image(systemName: "photo.on.rectangle").font(.title2)
                                Text("图库").font(.system(size: 11, weight: .bold))
                            }
                            .frame(width: 56, height: 88)
                        }
                    }
                    .foregroundStyle(.white)
                    .padding(.top, 35)
                    .padding(.bottom, 32)
                }
            }
            .padding(.horizontal, 24)
        }
    }

    private func exampleLeafCameraPage(size: CGSize) -> some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader("拍摄叶片局部", light: true)
                Text("第 2 张 · 叶片局部")
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(ink)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.white, in: Capsule()).padding(.top, 48)
                Text("再拍一张完整叶片，保留叶缘与叶脉")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                    .padding(.top, 12)
                RoundedRectangle(cornerRadius: 28)
                    .strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [9, 7]))
                    .frame(maxWidth: .infinity)
                    .frame(height: min(size.height * 0.43, 361))
                    .padding(.horizontal, 12).padding(.top, 20)
                Spacer()
                Text("站在原地拍，不需要摘叶")
                    .font(.system(size: 12)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                Button {
                    exampleLeafWasRetaken = isRetakingExampleLeaf
                    capturedImage = UIImage(named: exampleLeafWasRetaken ? "V6GinkgoExampleLeaf" : "V6GinkgoExampleLeafBlurry")
                    photoOrigin = .example
                    crop = CGRect(x: 0.17, y: 0.15, width: 0.66, height: 0.7)
                    go(to: .crop)
                } label: {
                    Circle().fill(.white).frame(width: 70, height: 70)
                        .padding(9)
                        .overlay { Circle().stroke(.white, lineWidth: 3) }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(V6FullAreaButtonStyle())
                .accessibilityLabel("拍摄叶片局部")
                .padding(.top, 35).padding(.bottom, 32)
            }.padding(.horizontal, 24)
        }.frame(width: size.width, height: size.height)
    }

    private var retakeBackground: Image {
        if step == .blurred, let capturedImage { return Image(uiImage: capturedImage) }
        return Image(isRetakingExampleLeaf ? "V6GinkgoExampleLeaf" : "V6GinkgoExampleLeafBlurry")
    }

    private func retakePage(size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader("这张需要重拍", light: true).padding(.horizontal, 24)
            Text(qualityIssue == .occluded ? "叶片被遮挡" : "照片需要更清楚")
                .font(.system(size: 11, weight: .bold)).foregroundStyle(coral)
                .padding(.horizontal, 20).padding(.vertical, 9)
                .background(.white, in: Capsule())
                .padding(.leading, 24).padding(.top, 35)
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(.yellow, style: StrokeStyle(lineWidth: 3, dash: [10, 7]))
                Text("◎").font(.system(size: 35)).foregroundStyle(.white)
                    .frame(width: 61, height: 61).background(.white.opacity(0.15), in: Circle())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Image("V6RetakeFocusSpark").resizable().scaledToFit().frame(width: 30, height: 30)
                    .padding(.trailing, 12).padding(.top, 35)
                Circle().fill(.yellow).frame(width: 11, height: 11)
                    .padding(.trailing, 10).padding(.top, 83)
            }
            .frame(width: min(size.width - 96, 249), height: min(size.height * 0.32, 247))
            .frame(maxWidth: .infinity).padding(.top, 36)
            Spacer(minLength: 18)
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(muted.opacity(0.35)).frame(width: 49, height: 5)
                    .frame(maxWidth: .infinity).padding(.bottom, 18)
                Text(qualityIssue == .blurry ? "轻点叶片，重新对焦" : "再给叶子一点空间").font(.system(size: 25, weight: .bold)).foregroundStyle(ink)
                Text(qualityIssue == .blurry ? "稳住手机，轻点叶片对焦，等叶缘和叶脉清楚后再按快门。"
                     : qualityIssue == .occluded ? "离远一点，轻点叶片对焦，然后再按快门。" : qualityIssue.guidance)
                    .font(.system(size: 14)).foregroundStyle(muted).padding(.top, 10)
                HStack(spacing: 10) {
                    ForEach(["01 对准叶片", "02 轻点对焦"], id: \.self) { instruction in
                        Text(instruction).font(.system(size: 11, weight: .bold))
                            .foregroundStyle(ink).frame(width: 127, height: 31)
                            .background(V6PageStyle.mint, in: Capsule())
                    }
                }.padding(.top, 18)
                Button("重新拍照", action: beginEvidenceCapture)
                    .buttonStyle(V6PrimaryButtonStyle(color: coral)).padding(.top, 24)
                if isExample {
                    Text("也可以换一张图库照片").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(muted).frame(maxWidth: .infinity).padding(.top, 5)
                } else {
                    Button(action: openPhotoLibrary) {
                        Text("也可以换一张图库照片").font(.system(size: 11, weight: .bold))
                            .foregroundStyle(muted).frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
            .padding(.horizontal, 24).padding(.top, 13).padding(.bottom, 14)
            .background(cream, in: UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28))
        }
    }

    private var permissionCard: some View {
        VStack(spacing: 15) {
            Image(systemName: "camera.fill")
                .font(.system(size: 32)).foregroundStyle(ink)
                .frame(width: 70, height: 70)
                .background(Color(red: 0.87, green: 0.96, blue: 0.94), in: Circle())
            Text("允许“探植记”使用相机？")
                .font(.system(size: 20, weight: .bold))
            Text("打开后就能直接拍照识别。照片只用于这次发现，你也可以从图库选图。")
                .font(.system(size: 13)).foregroundStyle(muted)
                .multilineTextAlignment(.center)
            Button("允许使用相机") { Task { await camera.requestAccess() } }
                .buttonStyle(V6PrimaryButtonStyle(color: ink))
            Button(action: openPhotoLibrary) {
                Text("暂不允许 · 改用图库").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(muted)
            }
        }
        .foregroundStyle(ink)
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(.white, in: RoundedRectangle(cornerRadius: 28))
    }

    private var permissionDeniedCard: some View {
        VStack(spacing: 20) {
            Image(systemName: "camera.fill").font(.system(size: 54))
            Text(camera.errorMessage ?? "相机权限还没打开")
                .font(.system(size: 24, weight: .bold))
            Text("可以从图库选择照片，继续认识植物。")
                .font(.subheadline).multilineTextAlignment(.center)
            Button(action: openPhotoLibrary) {
                Text("从图库选择").frame(maxWidth: .infinity)
            }
            .buttonStyle(V6PrimaryButtonStyle(color: coral))
            Button("去系统设置开启") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.subheadline.bold())
        }
        .foregroundStyle(.white)
    }

    private func cropPage(size: CGSize) -> some View {
        let selectingLeaf = isExample && evidenceRound > 0
        return VStack(alignment: .leading, spacing: 0) {
            pageHeader(selectingLeaf ? "选中这片叶子" : "选中这株植物", light: false)
            Text(isExample ? (evidenceRound == 0 ? (store.isDemo ? "整株照片 · 1/2" : "示例 1/2 · 内置整株照片") : (store.isDemo ? "叶片照片 · 2/2" : "示例 2/2 · 内置叶片照片")) : "刚拍的照片")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(red: 88 / 255, green: 182 / 255, blue: 107 / 255))
                .padding(.top, 24)
            V6PhotoCropView(image: capturedImage, crop: $crop, onSelectSubject: { point in
                guard !isExample, let selection = cropAnalysis?.crop(at: point) else { return }
                automaticCropID = nil
                crop = selection
                hasSuggestedCrop = true
            }, onEditingChanged: { editing in
                cropIsEditing = editing
                if editing { automaticCropID = nil; hasSuggestedCrop = false }
            })
            .frame(height: min(size.height * 0.52, 448))
            .padding(.top, 17)
            Spacer(minLength: 18)
            Text(selectingLeaf ? "框住这片叶子" : "框住整株植物")
                .font(.system(size: 24, weight: .bold)).foregroundStyle(ink)
            Text(selectingLeaf ? "拖动边角，让完整叶片和叶脉留在框内。"
                 : isExample ? "拖动边角，让树冠和树干都留在框内。"
                 : automaticCropID != nil ? "正在寻找主体，也可以直接拖动边角选框。"
                 : hasSuggestedCrop ? "已框选主体，可轻点其他植物换框，或拖动边角微调。"
                 : "拖动边角框住植物；也可以轻点植物，尝试智能选框。")
                .font(.system(size: 13)).foregroundStyle(muted).padding(.top, 8)
            Button(isExample ? "开始判断" : "识别这株") { startRecognition() }
                .disabled(cropIsEditing)
                .buttonStyle(V6PrimaryButtonStyle(color: coral)).padding(.top, 34)
            if !isExample {
                Button(action: {
                    go(to: .camera, forward: false)
                    camera.activate()
                }) {
                    Text("重新选择照片")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 28)
    }

    private var plantName: String { confirmedPlant?.species.chineseName ?? "银杏" }
    private var rewardedSeed: V6GardenObjectKind? { isExample ? .ginkgo : receipt?.rewardedSeed }
    private var hasDesignedPlant: Bool {
        isExample || confirmedPlant.flatMap { V6DesignedSpecies.gardenKind(for: $0.species.speciesId) } != nil
    }

    private func resultPage(size: CGSize) -> some View {
        VStack(spacing: 0) {
            pageHeader("发现结果", light: false).padding(.horizontal, 24)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    imageCard(height: min(size.width * 273 / 393, 300))
                        .overlay(alignment: .topLeading) {
                            Text(isExample ? (store.isDemo ? "第一次探索" : "教学示例") : hasDesignedPlant ? "物种已识别" : "识别完成")
                                .font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(coral, in: Capsule()).padding(14)
                        }
                        .padding(.top, 25)
                    Text(isExample ? (store.isDemo ? "第一次认识银杏" : "示例判断 · 银杏") : "物种已确认")
                        .font(.system(size: 12, weight: .bold)).foregroundStyle(.green).padding(.top, 22)
                    Text("原来是\(plantName)！")
                        .font(.system(size: 35, weight: .bold)).foregroundStyle(ink).padding(.top, 8)
                    Text(isExample ? "整株与叶片照片一起，帮助判断植物的整体外观。" : confirmedPlant?.species.scientificName ?? "")
                        .font(.system(size: 14)).foregroundStyle(muted).padding(.top, 10)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("照片中识别到的信息").font(.system(size: 13, weight: .bold))
                        Text(isExample ? "示例照片中的植物是\(plantName)。" : "这组照片中的植物识别为\(plantName)。")
                        Text(evidencePhotos.count > 1
                             ? "这次结合了 \(evidencePhotos.count) 张照片，整株和局部画面可以互相补充。"
                             : "这次参考了 1 张照片，也可以补拍整株和叶片，留下更完整的记录。")
                        Text(isExample ? "这是用于认识植物的教学照片，可以先练习看整株，再看局部。"
                             : evidencePhotos.contains(where: { $0.origin == .library })
                             ? "图库照片已保留，可以用来参考植物外观；回访时再拍下现场的新变化。"
                             : "照片和这次发现会一起保存，之后可以对照它们，看看植物有了什么新变化。")
                        let stateSummary = V6PlantStateText.summary(evidencePhotos.compactMap(\.stateAnalysis))
                        let candidates = V6PlantStateText.suggestionSummary(evidencePhotos.compactMap(\.stateAnalysis))
                        Text(!stateSummary.isEmpty ? "照片中的状态 · " + stateSummary
                             : !candidates.isEmpty ? "阶段参考 · " + candidates + "，待现场确认"
                             : "这张照片暂未识别出明确阶段，可以继续观察。")
                            .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                            .font(.system(size: 13)).foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
                        Text("下次可以留意 · " + (confirmedPlant.flatMap { V6DesignedSpecies.gardenKind(for: $0.species.speciesId) }?.definition?.observationTip
                             ?? "尽量拍同一部位、相近角度，回访时会更容易发现变化。"))
                            .font(.system(size: 13)).foregroundStyle(muted)
                    }
                    .foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(17).background(.white, in: RoundedRectangle(cornerRadius: 19)).padding(.top, 22)
                    if !isExample, let receipt {
                        ForEach(evidencePhotos.filter { $0.stateAnalysis?.suggestedLabels.isEmpty == false && initialStateDraft == nil }) { photo in
                            V6PlantStateSuggestionView(archiveID: receipt.archiveID, photoID: photo.id).padding(.top, 14)
                        }
                    }
                    if isExample {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("教学礼物 · 银杏种子 ×1").font(.headline)
                            Text("收下种子，回到花园种下吧。实拍建档后，才会拥有对应的植物分身。")
                                .font(.subheadline).foregroundStyle(muted)
                        }
                        .padding(17).frame(maxWidth: .infinity, alignment: .leading)
                        .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 19)).padding(.top, 14)
                    } else if receipt != nil {
                        Button { isNaming = true } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text("植物分身已确认建立")
                                    .font(.system(size: 12, weight: .bold)).foregroundStyle(.green)
                                HStack {
                                    Text(archiveName).font(.system(size: 17, weight: .bold))
                                    Spacer()
                                    Image(systemName: "pencil")
                                }
                            }
                            .foregroundStyle(ink).padding(17)
                            .background(Color(red: 0.87, green: 0.96, blue: 0.94), in: RoundedRectangle(cornerRadius: 19))
                        }.buttonStyle(V6FullAreaButtonStyle()).padding(.top, 14)
                    }
                    if !hasDesignedPlant {
                        Text("已保留识别结果与照片，当前图鉴尚未收录这株植物，暂不发放种子。")
                            .font(.system(size: 13)).foregroundStyle(muted).padding(.top, 14)
                    }
                }.frame(width: max(0, size.width - 48)).padding(.horizontal, 24).padding(.bottom, 16)
            }
            Button(!isExample && receipt == nil ? "下一步：预览植物分身" : isExample || didRewardThisFlow ? "收下\(plantName)种子" : "查看档案") { finishResult() }
                .buttonStyle(V6PrimaryButtonStyle(color: coral))
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 16)
        }.frame(width: size.width, height: size.height)
    }

    private func finishResult() {
        if !isExample, receipt == nil {
            go(to: .initialConfirmation)
            return
        }
        if isExample {
            guard store.finishGinkgoExample(name: archiveName, locationHint: archiveLocation, photos: evidencePhotos) else {
                errorMessage = store.feedback
                return
            }
            didRewardThisFlow = true
        } else if let receipt {
            do { try store.updatePlantArchive(id: receipt.archiveID, name: archiveName, locationHint: archiveLocation) }
            catch { errorMessage = error.localizedDescription; return }
        }
        if didRewardThisFlow { go(to: .reward) }
        else if let receipt, let onArchive { onArchive(receipt.archiveID) }
        else { close() }
    }

    private func rewardPage(size: CGSize) -> some View {
        let contentWidth = max(0, size.width - 48)
        return VStack(spacing: 0) {
            pageHeader("新发现奖励", light: false)
                .padding(.horizontal, 24)
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    VStack(spacing: 12) {
                        ZStack {
                            Image("V6RewardOuterGlow").resizable().scaledToFit()
                            Image("V6RewardInnerGlow").resizable().scaledToFit().padding(40)
                            Image(rewardedSeed == .ginkgo ? "V6GinkgoSeedReward" : rewardedSeed?.imageName() ?? "V6GinkgoSeedReward").resizable().scaledToFit()
                                .frame(width: 400, height: 400).offset(y: -64)
                        }
                        .frame(width: min(contentWidth, 304), height: min(contentWidth, 304))
                        .padding(.top, 28)
                        .scaleEffect(rewardArtworkVisible || reduceMotion ? 1 : 0.94)
                        .offset(y: rewardArtworkVisible || reduceMotion ? 0 : 14)
                        .opacity(rewardArtworkVisible ? 1 : 0)
                        Text("\(plantName)种子 ×1")
                            .font(.system(size: 31, weight: .bold)).foregroundStyle(ink)
                            .padding(.top, 20)
                        Text("已经放进你的种子背包")
                            .font(.system(size: 15)).foregroundStyle(muted)
                            .padding(.bottom, 22)
                    }
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 1, green: 241 / 255, blue: 198 / 255))
                    HStack(spacing: 12) {
                        if isExample {
                            Image("V6Badge33").resizable().scaledToFit()
                                .frame(width: 54, height: 54)
                                .accessibilityHidden(true)
                        } else {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 30)).foregroundStyle(.green)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("第一次认识\(plantName)").font(.system(size: 16, weight: .bold))
                            Text(isExample ? (store.isDemo ? "图鉴已解锁 · 档案已保存" : "图鉴已解锁 · 示例档案已保存") : "图鉴已解锁 · 真实档案已保存")
                                .font(.system(size: 12)).foregroundStyle(muted)
                            if isExample {
                                Text("获得徽章 · 欢迎加入探植记")
                                    .font(.system(size: 12, weight: .bold)).foregroundStyle(ink)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(ink).padding(18)
                    .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 20))
                    .padding(.horizontal, 24).padding(.top, 24)
                    .opacity(rewardDetailsVisible ? 1 : 0)
                    .offset(y: rewardDetailsVisible || reduceMotion ? 0 : 10)
                }
            }
            Button("去花园种下") {
                if let onGarden { onGarden() } else { close() }
            }
                .buttonStyle(V6PrimaryButtonStyle(color: ink))
                .padding(.horizontal, 24).padding(.top, 16)
            if let onTwin, let archiveID = rewardArchiveID {
                Button(action: { onTwin(archiveID) }) {
                    Text("查看这株植物的分身")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(V6PressFeedbackStyle())
            }
            Color.clear.frame(height: 16)
        }
        .frame(width: size.width, height: size.height)
        .task {
            rewardArtworkVisible = false
            rewardDetailsVisible = false
            withAnimation(V6Motion.reward(reduceMotion: reduceMotion)) {
                rewardArtworkVisible = true
            }
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 30 : 100))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.22)) {
                rewardDetailsVisible = true
            }
        }
    }

    private var rewardArchiveID: UUID? {
        isExample ? nil : receipt?.archiveID
    }

    private func evidencePage(size: CGSize) -> some View {
        VStack(spacing: 0) {
            pageHeader("还差一点线索", light: true).padding(.horizontal, 24)
            HStack {
                Text("整株照片已保留").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(ink).padding(.horizontal, 18).padding(.vertical, 10)
                    .background(.white, in: Capsule())
                Spacer()
            }.padding(.horizontal, 24).padding(.top, 20)
            Spacer(minLength: 12)
            HStack(alignment: .bottom) {
                Image("V6HomeLeaf").resizable().scaledToFit().padding(10)
                    .frame(width: 44, height: 44).background(Color.yellow, in: Circle())
                Spacer()
                if isExample {
                    Image("V6GinkgoExampleLeaf").resizable().scaledToFill()
                        .frame(width: 120, height: 120).clipShape(Circle())
                        .overlay { Circle().stroke(.white, lineWidth: 8) }
                        .overlay { Circle().stroke(Color.yellow, lineWidth: 3) }
                        .accessibilityHidden(true)
                }
            }.padding(.horizontal, 28).padding(.bottom, 24)
            VStack(alignment: .leading, spacing: 18) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(isExample ? "再拍一张叶片局部" : "再补一项观察")
                            .font(.system(size: 26, weight: .bold)).foregroundStyle(ink)
                        Text(evidencePrompt).font(.system(size: 14)).foregroundStyle(muted)
                        if asksDescription {
                            TextField("用自己的话描述你看到的样子", text: $observationNote, axis: .vertical)
                                .lineLimit(2...4).padding(12)
                                .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Button(isExample ? "再次拍摄叶片" : "继续拍照", action: beginEvidenceCapture)
                    .buttonStyle(V6PrimaryButtonStyle(color: coral))
                if !isExample {
                    Button(action: {
                        // After one supplement the child may decide this plant is not
                        // in the catalog; save the evidence and end instead of looping.
                        if evidenceRound > 0 { evidenceExhausted = true }
                        savePending()
                    }) {
                        Text(evidenceRound > 0 ? "可能不在图鉴里，先保存结束" : "现在不方便，先保存")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
            }
            .padding(24).frame(height: min(size.height * 0.49, 390))
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                    .fill(cream).ignoresSafeArea(edges: .bottom)
            }
        }
        .frame(width: size.width, height: size.height)
    }

    private func pendingPage(size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader("发现已保存", light: false)
            imageCard(height: min(size.height * 0.35, 283))
                .overlay(alignment: .topLeading) {
                    Text("待确认").font(.system(size: 11, weight: .bold)).foregroundStyle(ink)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(.white, in: Capsule()).padding(14)
                }
                .padding(.top, 34)
            Text(evidenceExhausted ? "暂时认不出它" : "这次发现先收好了")
                .font(.system(size: 28, weight: .bold)).foregroundStyle(ink)
                .padding(.top, 34)
            Text(evidenceExhausted
                 ? "补充的线索还不够确认。它可能还不在探植记的图鉴里，照片和线索已保存为待确认发现。"
                 : "照片和线索已经保留。下次补拍清楚的叶片，我们再一起确认它是谁。")
                .font(.system(size: 14)).foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            VStack(alignment: .leading, spacing: 9) {
                Text("目前不会发放种子").font(.system(size: 14, weight: .bold))
                Text("确认后会保存档案；当前图鉴已设计的物种才会发种子")
                    .font(.system(size: 12)).foregroundStyle(muted)
            }
            .foregroundStyle(ink).frame(maxWidth: .infinity, alignment: .leading)
            .padding(17).background(.white, in: RoundedRectangle(cornerRadius: 19))
            .padding(.top, 34)
            Spacer()
            if evidenceExhausted {
                Button("回到花园") { close() }
                    .buttonStyle(V6PrimaryButtonStyle(color: ink))
            } else {
                Button("继续补证据") {
                    beginEvidenceCapture()
                }
                .buttonStyle(V6PrimaryButtonStyle(color: ink))
                Button(action: { close() }) {
                    Text("先回花园")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 12)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 28)
    }

    private func issuePage(title: String, headline: String, detail: String,
                           action: String, size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            pageHeader(title, light: false)
            imageCard(height: min(size.height * 0.40, 341)).padding(.top, 34)
            Text(headline).font(.system(size: 25, weight: .bold)).foregroundStyle(ink)
                .padding(.top, 30)
            Text(detail).font(.system(size: 14)).foregroundStyle(muted).padding(.top, 16)
            if step == .insufficient, asksDescription {
                TextField("用自己的话记录观察（不会单独确认物种）", text: $observationNote, axis: .vertical)
                    .lineLimit(2...4).padding(14).background(.white, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.top, 18)
            }
            Spacer()
            Button(action) {
                beginEvidenceCapture()
            }
            .buttonStyle(V6PrimaryButtonStyle(color: ink))
            if step != .notPlant, !isExample {
                Button(action: {
                    if step == .insufficient { savePending() }
                    else { go(to: .camera, forward: false) }
                }) {
                    Text(step == .insufficient ? "先保存发现" : "改用图库照片")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 13)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 24).padding(.bottom, 28)
    }

    private func imageCard(height: CGFloat) -> some View {
        // A filled photo reports its natural width; keeping it in an overlay stops a
        // wide photo from widening the page and pushing the text off the left edge.
        Color.clear
            .frame(maxWidth: .infinity).frame(height: height)
            .overlay {
                Group {
                    if let capturedImage {
                        V6RecognitionCropPreview(image: capturedImage, crop: draftPhoto?.cropRect?.cgRect ?? crop,
                                                 fileURL: draftPhoto.flatMap(store.photoURL))
                    } else {
                        Image("V6GinkgoExamplePhoto").resizable().scaledToFill()
                    }
                }
            }
            .clipped().clipShape(RoundedRectangle(cornerRadius: 25))
    }

    private func pageHeader(_ title: String, light: Bool) -> some View {
        // Exploration content is inset 24pt; the header keeps the shared screen grid.
        V6PageHeader(title: title, onBack: goBack, light: light)
            .padding(.horizontal, -24)
    }

    private func go(to next: V6ExploreStep, forward: Bool = true) {
        if next != .crop { automaticCropID = nil }
        if step != next { V6SoundEffects.shared.play(.page) }
        goesForward = forward
        withAnimation(V6Motion.drawer(reduceMotion: reduceMotion)) { step = next }
    }

    private func close() {
        photoImportTask?.cancel()
        recognitionTask?.cancel()
        if !isExample && ((capturedImage != nil && draftPhoto == nil) ||
            evidencePhotos.contains { $0.imagePath.hasPrefix("PhotoDrafts/") } ||
            draftPhoto?.imagePath.hasPrefix("PhotoDrafts/") == true) {
            confirmsExit = true
        } else { finishClosing() }
    }

    private func finishClosing() {
        recognitionTask?.cancel()
        camera.stop()
        if let onClose { onClose() } else { dismiss() }
    }

    private func replaceCapturedPhoto(_ image: UIImage, origin: V6PhotoOrigin) {
        recognitionTask?.cancel()
        if let old = draftPhoto {
            evidencePhotos.removeAll { $0.id == old.id }
            let files = store.photoFiles
            Task { await V6PhotoStorage.discardDraft(old.imagePath, files: files) }
        }
        capturedImage = image
        cropAnalysis = nil
        draftPhoto = nil
        photoOrigin = origin
        hasSuggestedCrop = false
        automaticCropID = UUID()
    }

    private func goBack() {
        photoImportTask?.cancel()
        recognitionTask?.cancel()
        switch step {
        case .introduction: close()
        case .camera:
            if isExample && evidenceRound > 0 {
                capturedImage = UIImage(named: "V6GinkgoExampleWhole")
                evidenceRound = 0
                isRetakingExampleLeaf = false
                exampleLeafWasRetaken = false
                go(to: .insufficient, forward: false)
            } else { camera.stop(); go(to: .introduction, forward: false) }
        case .crop:
            if isExample {
                if evidenceRound > 0 { go(to: .camera, forward: false) }
                else { go(to: .introduction, forward: false) }
            }
            else { go(to: .camera, forward: false); camera.activate() }
        case .initialConfirmation:
            guard !savingInitialState else { return }
            plantLocation.cancel()
            go(to: .result, forward: false)
        case .reward: go(to: .result, forward: false)
        case .insufficient:
            if isExample {
                evidenceRound = 0
                capturedImage = UIImage(named: "V6GinkgoExampleWhole")
                crop = CGRect(x: 0.03, y: 0.03, width: 0.94, height: 0.94)
                evidencePhotos.removeAll { ($0.evidenceRound ?? 0) > 0 }
                draftPhoto = evidencePhotos.first
            }
            go(to: .crop, forward: false)
        case .result:
            if isExample { go(to: .crop, forward: false) }
            else { close() }
        case .checking, .blurred, .notPlant, .pending:
            go(to: .crop, forward: false)
        }
    }

    @MainActor private func locateCurrentPlant() async {
        let previousText = archiveLocation
        if let fix = await plantLocation.locate(), !Task.isCancelled {
            pendingLocationFix = fix
            if archiveLocation == previousText { archiveLocation = fix.address }
            if let id = receipt?.archiveID {
                do { try store.setPlantLocation(archiveID: id, fix: fix, locationHint: archiveLocation) }
                catch { store.feedback = error.localizedDescription }
            }
        }
    }

    private func confirmInitialState() {
        guard !savingInitialState, var initial = initialStateDraft, let result = confirmedPlant else { return }
        initial.confirmedAt = initial.confirmedAt ?? store.gardenNow
        initialStateDraft = initial
        savingInitialState = true
        recognitionTask = Task { @MainActor in
            defer { savingInitialState = false }
            do {
                let (newReceipt, stored) = try await store.withStoredPhotos(evidencePhotos) {
                    try store.confirmRealPlant(result, photos: $0, initialState: initial,
                                               locationFix: pendingLocationFix, locationHint: archiveLocation)
                }
                receipt = newReceipt
                evidencePhotos = stored
                if let id = draftPhoto?.id { draftPhoto = stored.first { $0.id == id } }
                archiveName = store.current.archives.first { $0.id == newReceipt.archiveID }?.nickname ?? initial.nickname
                didRewardThisFlow = newReceipt.rewardedSeed != nil
                if didRewardThisFlow { go(to: .reward) }
                else if let onTwin { onTwin(newReceipt.archiveID) }
                else if let onArchive { onArchive(newReceipt.archiveID) }
                else { close() }
            } catch is CancellationError { }
            catch { errorMessage = error.localizedDescription }
        }
    }

    private func startRecognition() {
        automaticCropID = nil
        recognitionTask?.cancel()
        recognitionTask = Task { await recognize() }
    }

    private func recognize() async {
        guard capturedImage != nil else { return }
        go(to: .checking)
        do {
            let photo = try await storedPhoto()
            try Task.checkCancellation()
            if let index = evidencePhotos.firstIndex(where: { $0.id == photo.id }) { evidencePhotos[index] = photo }
            else { evidencePhotos.append(photo) }
            let inputs = evidencePhotos.map { photo -> V6RecognitionInput in
                return .init(photoID: photo.id, fileURL: photo.origin == .example ? nil : store.photoURL(photo), crop: photo.cropRect?.cgRect ?? CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            let adapter: any V6PlantRecognizing = isExample ? V6ExampleRecognizer(leafPhotoWasRetaken: exampleLeafWasRetaken) : recognizer
            let outcome = try await adapter.recognize(photos: inputs, evidenceRound: evidenceRound)
            try Task.checkCancellation()
            guard step == .checking else { return }
            switch outcome {
            case .confirmed(let result):
                if isExample {
                    var annotated: [V6ObservationPhoto] = []
                    for var photo in evidencePhotos {
                        if let data = UIImage(named: photo.imagePath)?.jpegData(compressionQuality: 0.95) {
                            let input = V6RecognitionInput(photoID: photo.id, imageData: data,
                                crop: photo.cropRect?.cgRect ?? CGRect(x: 0, y: 0, width: 1, height: 1))
                            do {
                                photo.stateAnalysis = try await V6PlantStateRecognizer.shared.analyze(input: input,
                                    speciesID: result.species.speciesId,
                                    scope: (photo.evidenceRound ?? 0) == 0 ? .wholePlant : .organDetail)
                            } catch is CancellationError { throw CancellationError() }
                            catch { photo.stateAnalysis = nil }
                        }
                        annotated.append(photo)
                    }
                    try Task.checkCancellation()
                    evidencePhotos = annotated
                    confirmedPlant = result
                    archiveName = store.isDemo ? "我的银杏" : "银杏示例"
                    archiveLocation = store.isDemo ? "校门右侧" : "示例位置 · 校门右侧"
                } else {
                    let annotated = try await store.analyzePlantStates(evidencePhotos, speciesID: result.species.speciesId, scope: .organDetail)
                    try Task.checkCancellation()
                    confirmedPlant = result
                    evidencePhotos = annotated
                    draftPhoto = annotated.first { $0.id == photo.id }
                    initialStateDraft = store.initialStateDraft(result: result, photos: annotated)
                    archiveName = initialStateDraft?.nickname ?? "我的\(result.species.chineseName)"
                    archiveLocation = pendingLocationFix?.address ?? ""
                    go(to: .result)
                    return
                }
                go(to: .result)
            case .needsEvidence(_, let prompt, let asksDescription):
                evidencePrompt = prompt
                self.asksDescription = asksDescription
                go(to: .insufficient)
            case .quality(let issue, let failedPhotoID):
                guard let failedPhoto = evidencePhotos.first(where: { $0.id == failedPhotoID }) else {
                    throw V6RecognitionError.invalidOutput
                }
                qualityIssue = issue
                // A restored older item can fail before the newest supplement.
                // Retake that item while retaining the child's other evidence.
                if failedPhotoID != photo.id {
                    capturedImage = store.photoURL(failedPhoto).flatMap { UIImage(contentsOfFile: $0.path) }
                    photoOrigin = failedPhoto.origin
                    crop = failedPhoto.cropRect?.cgRect ?? CGRect(x: 0, y: 0, width: 1, height: 1)
                }
                draftPhoto = failedPhoto
                evidencePhotos.removeAll { $0.id == failedPhotoID }
                go(to: .blurred)
            case .notPlant:
                evidencePhotos.removeAll { $0.id == photo.id }
                go(to: .notPlant)
            case .pending:
                evidenceExhausted = true
                savePending()
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
            go(to: .crop, forward: false)
        }
    }

    private func beginEvidenceCapture() {
        recognitionTask?.cancel()
        if step == .insufficient || step == .pending {
            evidenceRound += 1
            if !observationNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let index = evidencePhotos.indices.last {
                evidencePhotos[index].observationNote = String(observationNote.prefix(500))
            }
        }
        if let old = draftPhoto, !evidencePhotos.contains(where: { $0.id == old.id }) {
            let files = store.photoFiles
            Task { await V6PhotoStorage.discardDraft(old.imagePath, files: files) }
        }
        draftPhoto = nil
        crop = CGRect(x: 0.17, y: 0.15, width: 0.66, height: 0.7)
        if isExample {
            isRetakingExampleLeaf = step == .blurred || isRetakingExampleLeaf
            evidenceRound = 1
            capturedImage = UIImage(named: "V6GinkgoExampleWhole")
            photoOrigin = .example
            go(to: .camera)
        } else {
            go(to: .camera)
            camera.activate()
        }
    }

    private func savePending(closeAfterSaving: Bool = false) {
        guard !isExample else { return }
        recognitionTask?.cancel()
        recognitionTask = Task {
            do {
                let photo = try await storedPhoto()
                try Task.checkCancellation()
                if let index = evidencePhotos.firstIndex(where: { $0.id == photo.id }) { evidencePhotos[index] = photo }
                else { evidencePhotos.append(photo) }
                let (_, stored) = try await store.withStoredPhotos(evidencePhotos) { try store.savePendingPhotos($0) }
                evidencePhotos = stored
                draftPhoto = stored.first { $0.id == photo.id }
                if closeAfterSaving { finishClosing() }
                else { go(to: .pending) }
            } catch is CancellationError { return }
            catch { errorMessage = error.localizedDescription; go(to: .crop, forward: false) }
        }
    }

    private func storedPhoto() async throws -> V6ObservationPhoto {
        guard let capturedImage else { throw CocoaError(.fileNoSuchFile) }
        let path: String
        if isExample {
            path = evidenceRound == 0 ? "V6GinkgoExampleWhole" : exampleLeafWasRetaken ? "V6GinkgoExampleLeaf" : "V6GinkgoExampleLeafBlurry"
        }
        else if let existingPath = draftPhoto?.imagePath { path = existingPath }
        else { path = try await V6PhotoStorage.saveAsync(capturedImage, files: store.photoFiles, sessionID: photoSessionID) }
        try Task.checkCancellation()
        var photo = V6ObservationPhoto(id: draftPhoto?.id ?? UUID(), origin: photoOrigin, imagePath: path,
                                      cropRect: V6CropRect(crop), capturedAt: draftPhoto?.capturedAt ?? .now)
        photo.recognitionGroupID = recognitionGroupID
        photo.evidenceRound = evidenceRound
        photo.observationNote = observationNote.isEmpty ? nil : String(observationNote.prefix(500))
        draftPhoto = photo
        return photo
    }
}

private struct V6PrimaryButtonStyle: ButtonStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 58)
            .background(color, in: RoundedRectangle(cornerRadius: 20))
            .contentShape(RoundedRectangle(cornerRadius: 20))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onChange(of:configuration.isPressed) { _,pressed in
                if pressed { V6SoundEffects.shared.play(.tap) }
            }
    }
}
