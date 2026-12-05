import AVFoundation
import Combine
import PhotosUI
import Speech
import SwiftUI
import UIKit

struct V6RevisitView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.v6NavigationBack) private var navigateBack
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var camera = V6Camera()
    @StateObject private var speech = V6ObservationSpeech()
    @State private var photoItem: PhotosPickerItem?
    @State private var capturedImage: UIImage?
    @State private var origin: V6PhotoOrigin = .camera
    @State private var step: Step = .introduction
    @State private var goesForward = true
    @State private var change = ""
    @State private var note = ""
    @State private var organ = ""
    @State private var observedStageID = ""
    @State private var plantState: V6InitialPlantState?
    @State private var previewField: V6InitialPlantState.PreviewField = .reproductive
    @State private var samePlantConfirmed = false
    @State private var restored = false
    @State private var helpCount = 0
    @State private var choosesPart = false
    @State private var markedPoint: V6ObservationPoint?
    @State private var error: String?
    @State private var saving = false
    @State private var saveTask: Task<Void, Never>?
    @State private var saveGeneration = UUID()
    @State private var photoSessionID = UUID()
    @State private var photoSessionClosed = false
    @State private var draft: V6ObservationPhoto?
    @FocusState private var describing: Bool
    private let archiveID: UUID
    var intent: V6RevisitIntent = .free
    var letterID: UUID?
    let onArchive: (UUID) -> Void
    let onExplore: () -> Void
    var onExit: (() -> Void)? = nil

    init(archiveID: UUID, intent: V6RevisitIntent = .free, letterID: UUID? = nil,
         onArchive: @escaping (UUID) -> Void, onExplore: @escaping () -> Void,
         onExit: (() -> Void)? = nil) {
        self.archiveID = archiveID
        self.intent = intent; self.letterID = letterID
        self.onArchive = onArchive; self.onExplore = onExplore; self.onExit = onExit
    }

    private enum Step { case introduction, capture, compare, saved }
    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == archiveID } }
    private var letter: V6GardenLetter? { store.letters.first { $0.id == letterID && $0.archiveID == archiveID } }
    private var guide: V6ObservationGuide { letter?.definition?.observationGuide ?? (intent == .free ? .free : .legacy(target: intent.rawValue)) }
    private var previous: V6ObservationPhoto? {
        guard var baseline = archive else { return nil }
        baseline.photos.removeAll { $0.id == draft?.id }
        if intent == .free, let id = plantState?.previousPhotoID {
            return baseline.photos.first { $0.id == id }
        }
        if let id = letterID.flatMap({ store.task(forLetter: $0)?.sourceEvidenceID }),
           let photo = baseline.photos.first(where: { $0.id == id }) { return photo }
        return intent == .free ? baseline.observationPhotos.max {
            max($0.capturedAt, $0.confirmedState?.confirmedAt ?? .distantPast) < max($1.capturedAt, $1.confirmedState?.confirmedAt ?? .distantPast)
        } : baseline.referencePhoto(for: guide.organs)
    }
    private var observedStages: [V6PlantDefinition.TwinStage] {
        (archive?.species.flatMap { V6ContentCatalog.shared.plant($0) }?.twinStages ?? []).filter {
            $0.referenceOnly != true && (intent == .free || guide.modelStageIDs.contains($0.id))
        }
    }
    private var canSaveStage: Bool { !["uncertain", "notSeen"].contains(guide.outcomeKinds?[change] ?? "") }
    private var plantName: String { archive?.plantName ?? "植物" }
    private var plant: V6PlantDefinition? { archive?.species.flatMap(store.content.plant) }
    private var observationNote: String {
        let typed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if intent == .free, typed.isEmpty, let plantState, let plant { return plantState.summary(for: plant) }
        return typed
    }
    private var canSave: Bool {
        store.canRevisitArchive(archiveID) && (letterID == nil || letterID.map(store.canRespondToObservation) == true) && samePlantConfirmed && !organ.isEmpty && !observationNote.isEmpty
            && (intent == .free || !change.isEmpty) && capturedImage != nil
            && (intent != .free || plantState != nil)
    }
    private var solved: Bool { letterID.map(store.isRealRevisitCompleted) ?? false }
    private var draftFingerprint: String { "\(note)|\(change)|\(organ)|\(observedStageID)|\(samePlantConfirmed)|\(markedPoint?.x ?? -1)|\(markedPoint?.y ?? -1)|\(plantState?.fields.map { $0.value ?? "?" }.joined(separator: ",") ?? "")|\(previewField.rawValue)" }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Group {
                    switch step {
                    case .introduction: introductionPage(size: geometry.size)
                    case .capture: capturePage
                    case .compare: comparisonPage
                    case .saved: ScrollView { savedPage }
                    }
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .id(step)
                .transition(V6Motion.pageTransition(forward: goesForward, reduceMotion: reduceMotion))
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background {
            (step == .saved || (step == .compare && intent == .free) ? V6ProfileStyle.mint : V6ProfileStyle.paper).ignoresSafeArea()
            if step == .capture { GeometryReader { viewport in captureBackground(size: viewport.size) }.ignoresSafeArea().allowsHitTesting(false) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .buttonStyle(V6PressFeedbackStyle())
        .v6SwipeBack(prefersNativePop: false, action: goBack)
        .v6BackSwipeSurface(resetOn:step)
        .onAppear {
            if let letterID { do { try store.beginObservation(letterID: letterID) } catch { self.error = error.localizedDescription } }
            if photoSessionClosed {
                photoSessionID = UUID(); photoSessionClosed = false
                if draft?.imagePath.hasPrefix("PhotoDrafts/") == true { draft = nil }
            }
            restoreDraft()
        }
        .onDisappear {
            if let letterID { do { try store.pauseObservation(letterID: letterID) } catch { store.feedback = error.localizedDescription } }
            camera.stop(); speech.stop(); persistDraft()
            let files = store.photoFiles
            let session = photoSessionID
            let pending = saveTask
            photoSessionClosed = true
            Task { await pending?.value; await V6PhotoStorage.discardSession(session, files: files) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && step == .capture && !store.isDemo { camera.activate() }
            else { camera.stop(); speech.stop(); persistDraft() }
        }
        .task(id: draftFingerprint) {
            do { try await Task.sleep(for: .milliseconds(350)); try Task.checkCancellation(); persistDraft() }
            catch { }
        }
        .onChange(of: camera.photo) { _, image in if let image { receive(image, origin: .camera) } }
        .onChange(of: change) { _, _ in if !canSaveStage { observedStageID = "" } }
        .onChange(of: organ) { _, value in
            if let point = markedPoint { markedPoint = .init(x: point.x, y: point.y, label: value) }
        }
        .onChange(of: speech.text) { _, text in if !text.isEmpty { note = text } }
        .onChange(of: speech.error) { _, message in if let message { error = message } }
        .task(id: photoItem) {
            guard let photoItem else { return }
            do {
                guard let data = try await photoItem.loadTransferable(type: Data.self), let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                guard !Task.isCancelled else { return }
                receive(image, origin: .library)
            } catch { self.error = "照片无法读取，请重新选择。" }
        }
        .confirmationDialog("标记观察部位", isPresented: $choosesPart) {
            ForEach(guide.organs, id: \.self) { label in
                Button(label) {
                    organ = label
                    if let point = markedPoint { markedPoint = .init(x: point.x, y: point.y, label: label) }
                }
            }
        }
        .alert("暂时无法完成", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("知道了", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }

    private func introductionPage(size: CGSize) -> some View {
        let scale = min(size.width / 393, 1.25)
        return VStack(spacing: 0) {
            // Use the same fixed header and insets as the other pushed pages.
            V6PageHeader(title: intent == .free ? "自由回访" : "回访植物", onBack: goBack)
                .zIndex(1)
            ScrollView {
                VStack(spacing: 0) {
                    V6CurrentCompanion(pose: .camera)
                        .frame(width: 146 * scale, height: 148 * scale)
                        .padding(.top, 12).accessibilityHidden(true).allowsHitTesting(false)
                    Text("再去看看老朋友").font(.system(size: 24, weight: .bold))
                        .padding(.top, 14)
                    if intent != .free {
                        Text(guide.question).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                            .multilineTextAlignment(.center).padding(.horizontal, 24).padding(.top, 10)
                    }
                    plantSelection.padding(.horizontal, 24).padding(.top, 20)
                    revisitPath(scale: scale).padding(.top, 24)
                    Text("没有变化，也值得记下来")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted).padding(.top, 24)
                    if store.canRevisitArchive(archiveID) {
                        Toggle("我确认回访的是档案里的同一株植物", isOn: $samePlantConfirmed)
                            .font(.subheadline).tint(V6ProfileStyle.teal)
                            .padding(.horizontal, 24).padding(.top, 20)
                        V6PageButton(title: draft == nil ? "开始回访" : "继续上次回访", action: {
                            if capturedImage != nil { go(to: .compare) } else { beginCapture() }
                        })
                            .disabled(!samePlantConfirmed).padding(24)
                    }
                }.frame(maxWidth: .infinity)
            }.scrollIndicators(.hidden)
        }
    }

    private var plantSelection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("这次回访的植物").font(.headline)
            Text(archive?.nickname ?? "档案暂不可用").font(.subheadline.bold())
                .accessibilityIdentifier("revisit-current-plant")
            Text(letterID == nil ? "回访当前分身对应的植物，记录会存入它的手帐。" : "这封来信对应这株植物，回访记录会存入它的手帐。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
            if let location = archive?.locationHint, store.canRevisitArchive(archiveID) {
                Label(location, systemImage: "mappin").font(.caption).foregroundStyle(V6ProfileStyle.muted)
            }
            if !store.canRevisitArchive(archiveID) {
                Text(archive == nil ? "没有找到这株植物的档案，请返回植物分身后重试。" : "这是一份教学示例，还没有关联到你在现场发现的真实植物。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                Button(action: onExplore) {
                    Label("拍照建立植物档案", systemImage: "camera")
                        .font(.subheadline.bold()).frame(minHeight: 44)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private func revisitPath(scale: CGFloat) -> some View {
        V6RevisitPathIllustration(scale: scale)
    }

    private var capturePage: some View {
        VStack(alignment: .leading, spacing: 28) {
            V6PageHeader(title: guide.captureTitle, onBack: goBack, light: true)
            VStack(alignment: .leading, spacing: 12) {
                Text(guide.captureTitle).font(.system(size: 18, weight: .bold))
                Text(guide.captureHint)
                    .font(.system(size: 12)).lineSpacing(4)
            }.foregroundStyle(.white).padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(V6ProfileStyle.ink.opacity(0.85), in: RoundedRectangle(cornerRadius: 24)).padding(.horizontal, 24)
            if intent != .free {
                HStack(alignment: .top, spacing: 18) {
                    if let previous { V6ObservationImage(photo: previous).frame(width: 91, height: 116).clipped().clipShape(RoundedRectangle(cornerRadius: 14)).overlay(alignment: .top) { photoTag("上次") }.allowsHitTesting(false) }
                    RoundedRectangle(cornerRadius: 20).stroke(.white, style: StrokeStyle(lineWidth: 2, dash: [10, 7])).frame(height: 210)
                }.padding(.horizontal, 24)
            }
            Spacer(minLength: 0)
            if !store.isDemo && camera.authorization != .authorized {
                Button(action: {
                    if camera.authorization == .notDetermined { Task { await camera.requestAccess() } }
                    else if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }) {
                    Text(camera.authorization == .notDetermined ? "允许使用相机" : "打开系统设置")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            if !store.isDemo, let message = camera.errorMessage { Text(message).font(.caption).foregroundStyle(.white).padding(.horizontal, 24) }
            HStack {
                PhotosPicker(selection: $photoItem, matching: .images) { Image(systemName: "photo").font(.title2).foregroundStyle(.white).frame(width: 56, height: 56) }.accessibilityLabel("从相册补充照片")
                Spacer()
                Button {
                    if store.isDemo { if let image = UIImage(named: exampleAsset) { receive(image, origin: .example) } }
                    else { camera.capture() }
                } label: { Circle().fill(V6ProfileStyle.coral).frame(width: 66, height: 66).padding(8).background(.white, in: Circle()) }
                    .disabled(!store.isDemo && (camera.authorization != .authorized || camera.errorMessage != nil)).accessibilityLabel("拍摄回访照片")
                Spacer(); Color.clear.frame(width: 56, height: 56)
            }.padding(24).background(.black.opacity(0.35))
        }
    }

    private var comparisonPage: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: intent == .free ? "这次有什么不同？" : "这次的真实记录", onBack: goBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label(archive?.nickname ?? "未选择植物", systemImage: "leaf")
                        .font(.subheadline.bold()).accessibilityIdentifier("revisit-selected-plant")
                    if intent == .free {
                        Text("对照两次照片，调整这次的植物分身")
                            .font(.title3.bold())
                        Text("点右侧的生长阶段、叶片和花果状态，分身会跟着变化；没看清可以选「暂不确定」。")
                            .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                        twinComparison
                    } else {
                        HStack(spacing: 13) {
                            if let previous { previousPhoto(previous) }
                            currentPhoto
                        }
                    }
                    if previous == nil { Text("还没有同部位的旧照片，这次先记录当前样子。")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted) }
                    Picker("观察部位", selection: $organ) {
                        Text("请选择部位").tag("")
                        ForEach(guide.organs, id: \.self) { Text($0).tag($0) }
                    }.tint(V6ProfileStyle.ink)
                    Text(intent == .free ? "对照照片，说出你的发现" : change.isEmpty ? "记下现场真正看到的样子" : change).font(.system(size: 23, weight: .bold))
                    if intent != .free {
                        VStack(spacing: 8) {
                            ForEach(guide.outcomes, id: \.self) { option in
                                Button {
                                    change = option
                                } label: {
                                    HStack { Text(option); Spacer(); Image(systemName: change == option ? "checkmark.circle.fill" : "circle") }
                                        .font(.system(size: 15, weight: .semibold)).padding(14).background(.white, in: RoundedRectangle(cornerRadius: 14))
                                }
                            }
                        }
                    }
                    if intent != .free && !observedStages.isEmpty {
                        Picker("现场部位状态（可选）", selection: $observedStageID) {
                            Text("暂不判断").tag("")
                            ForEach(observedStages) { Text($0.label).tag($0.id) }
                        }.disabled(!canSaveStage || origin != .camera)
                        Text("只有你在现场确认的状态，才会更新这株植物的观察线索；没看清就保留暂不判断。")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text(intent == .free ? "我的描述（可选）" : "我的描述").font(.headline)
                        TextField(guide.expressionPrompt, text: $note, axis: .vertical)
                            .focused($describing).lineLimit(3...5)
                            .onChange(of: note) { _, value in if value.count > 240 { note = String(value.prefix(240)) } }
                        HStack {
                            if markedPoint == nil {
                                Text("轻点照片圈出位置（可选）").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            } else {
                                Button("清除圈点") { markedPoint = nil }.font(.caption).frame(minHeight: 44)
                            }
                            Spacer()
                            Button {
                                if speech.recording { speech.stop() }
                                else { describing = false; Task { await speech.start() } }
                            } label: { Label(speech.recording ? "结束录音" : "语音说说", systemImage: "mic.fill").font(.system(size: 12, weight: .bold)).padding(10).background(V6ProfileStyle.mint, in: Capsule()) }
                        }
                        ForEach(Array(guide.helpSteps.prefix(helpCount).enumerated()), id: \.offset) { _, hint in
                            Text(hint).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                        }
                        if helpCount < guide.helpSteps.count {
                            Button("请伙伴提示一下") { helpCount += 1 }.frame(minHeight: 44)
                        }
                    }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 24))
                    if origin == .library { Text("相册补充会写入手帐，不计现场回访或解决来信。") .font(.caption).foregroundStyle(V6ProfileStyle.muted) }
                    Button(action: { beginCapture(forward: false) }) {
                        Text("重新拍摄")
                            .font(.subheadline.bold())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }.padding(24).disabled(saving)
            }
            V6PageButton(title: saving ? "正在保存…" : intent == .free ? "确认分身，保存这次回访" : "保存这次发现") { save() }.disabled(!canSave || saving).opacity(canSave ? 1 : 0.45).padding(24)
        }
    }

    private func previousPhoto(_ photo: V6ObservationPhoto) -> some View {
        V6ObservationImage(photo: photo).frame(maxWidth: .infinity).frame(height: 213).clipped()
            .overlay(alignment: .top) { photoTag("上次") }.clipShape(RoundedRectangle(cornerRadius: 18)).allowsHitTesting(false)
    }

    private var twinComparison: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                if let previous { previousPhoto(previous) }
                else {
                    RoundedRectangle(cornerRadius: 18).fill(V6ProfileStyle.paper)
                        .overlay { Text("暂无上次照片").font(.caption).foregroundStyle(V6ProfileStyle.muted) }.frame(height: 213)
                }
                Text("上次保存的分身").font(.subheadline.bold()).frame(minHeight: 40, alignment: .topLeading)
                let state = previous.flatMap { photo in plant.flatMap { archive?.savedPlantState(for: photo, plant: $0) } }
                twinPreview(state, editable: false)
                if let plant {
                    VStack(alignment: .leading, spacing: 14) {
                        savedStateRow("生长阶段", value: state?.growth.value, plant: plant)
                        savedStateRow("叶片状态", value: state?.leaf.value, plant: plant)
                        savedStateRow("花果状态", value: state?.reproductive.value, plant: plant)
                    }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 16))
                }
            }.frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                currentPhoto
                Text("这次分身 · 可调整").font(.subheadline.bold()).frame(minHeight: 40, alignment: .topLeading)
                twinPreview(plantState, editable: true)
                if let state = plantState {
                    V6PlantStatePickerRows(plant: plant, draft: Binding(get: { plantState ?? state }, set: { plantState = $0 }), previewField: $previewField, compact: true)
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16))
                } else {
                    ProgressView("准备分身…").font(.caption).frame(maxWidth: .infinity, minHeight: 80)
                }
            }.frame(maxWidth: .infinity)
        }
    }

    private func savedStateRow(_ title: String, value: String?, plant: V6PlantDefinition) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(V6ProfileStyle.muted)
            Text(V6InitialPlantState.label(for: value, plant: plant)).font(.subheadline)
        }
    }

    private func twinPreview(_ state: V6InitialPlantState?, editable: Bool) -> some View {
        let id = plant.flatMap { editable ? state?.revisitPreviewStageID(for: $0, focusing: previewField) : state?.currentStageID(for: $0) }
        let index = plant?.twinStages?.firstIndex { $0.id == id }
        return V6JourneyArtwork(archive: nil, stage: Double(index ?? 0), overview: index == nil, speciesID: plant?.id)
            .frame(height: 160).frame(maxWidth: .infinity)
            .background(V6ProfileStyle.paper.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
            .accessibilityLabel(editable ? "本次可调整的植物分身" : "上次保存的植物分身")
    }

    private var currentPhoto: some View {
        GeometryReader { geometry in
            if let capturedImage {
                Image(uiImage: capturedImage).resizable().scaledToFill().frame(width: geometry.size.width, height: geometry.size.height).clipped()
                    .overlay(alignment: .top) { photoTag("这次") }
                    .overlay(alignment: .topLeading) {
                        if let point = markedPoint {
                            Circle().stroke(V6ProfileStyle.yellow, lineWidth: 3).frame(width: 34, height: 34)
                                .position(x: point.x * geometry.size.width, y: point.y * geometry.size.height)
                        }
                    }
                    .contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        markedPoint = .init(x: min(1, max(0, tap.location.x / geometry.size.width)), y: min(1, max(0, tap.location.y / geometry.size.height)), label: organ.isEmpty ? "待选部位" : organ)
                        if organ.isEmpty { choosesPart = true }
                    })
            }
        }.frame(maxWidth: .infinity).frame(height: 213).clipShape(RoundedRectangle(cornerRadius: 18)).contentShape(Rectangle())
    }

    private var savedPage: some View {
        VStack(alignment: .leading, spacing: 24) {
            V6PageHeader(title: solved ? "来信已回应" : "回访已写进手帐", onBack: { onArchive(archiveID) })
            Spacer(minLength: 0)
            ZStack {
                Circle().fill(V6ProfileStyle.yellow).frame(width: 94, height: 94).offset(x: 108, y: -130)
                if let previous { V6ObservationImage(photo: previous).frame(width: 210, height: 245).clipped().padding(9).background(.white, in: RoundedRectangle(cornerRadius: 12)).offset(x: -14, y: -28) }
                if let capturedImage {
                    VStack(spacing: 14) {
                        Image(uiImage: capturedImage).resizable().scaledToFill().frame(width: 220, height: 250).clipped().clipShape(RoundedRectangle(cornerRadius: 6))
                        Text(origin == .library ? "相册补充" : origin == .example ? "教学示例" : "本次回访").font(.subheadline.bold())
                    }.padding(9).padding(.bottom, 15).background(.white, in: RoundedRectangle(cornerRadius: 12)).offset(x: 14, y: 25)
                }
            }.frame(maxWidth: .infinity).frame(height: 350).allowsHitTesting(false)
            Text("这株\(plantName) · \(origin == .library ? "相册补充" : origin == .example ? "教学示例" : "现场记录")").font(.caption.bold()).foregroundStyle(.green).padding(.horizontal, 24)
            Text("这次见面，记下来了").font(.system(size: 27, weight: .bold)).padding(.horizontal, 24)
            if intent != .free, let draft {
                V6PlantStateSuggestionView(archiveID: archiveID, photoID: draft.id).padding(.horizontal, 24)
            }
            if let comparison = archive?.photos.first(where: { $0.id == draft?.id })?.stateComparison {
                VStack(alignment: .leading, spacing: 8) {
                    Text("照片观察对照").font(.headline)
                    Text(comparison.summary).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                }.padding(.horizontal, 24)
            }
            Text(solved ? "对应的照片与发现入手帐，这封来信已解决。" : "照片和你记下的发现都已收进\(plantName)手帐。")
                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted).padding(.horizontal, 24)
            Spacer(minLength: 0)
            V6PageButton(title: "回到\(plantName)手帐", action: { onArchive(archiveID) }).padding(.horizontal, 24)
        }.padding(.bottom, 24)
    }

    private var exampleAsset: String { intent == .fruit ? "V6GinkgoExamplePhoto" : "V6GinkgoAutumnPhoto" }
    private func photoTag(_ text: String) -> some View { Text(text).font(.caption.bold()).padding(.horizontal, 12).padding(.vertical, 7).background(V6ProfileStyle.paper, in: Capsule()).padding(10) }
    private func captureBackground(size: CGSize) -> some View {
        ZStack {
            Color.black
            if !store.isDemo && camera.authorization == .authorized && camera.errorMessage == nil { V6CameraPreview(session: camera.session).frame(width: size.width, height: size.height).clipped() }
            else if store.isDemo { Image(exampleAsset).resizable().scaledToFill().frame(width: size.width, height: size.height).clipped() }
            else { Image(systemName: "camera").font(.system(size: 60)).foregroundStyle(.white.opacity(0.4)) }
            Color.black.opacity(0.2)
        }.frame(width: size.width, height: size.height).accessibilityHidden(true)
    }
    private func beginCapture(forward: Bool = true) {
        guard !saving, store.canRevisitArchive(archiveID), samePlantConfirmed else { return }
        speech.stop(); describing = false
        saveTask?.cancel()
        saveGeneration = UUID()
        if let draft, draft.origin != .example {
            let files = store.photoFiles
            Task { await V6PhotoStorage.discardDraft(draft.imagePath, files: files) }
        }
        var replacement = makeDraft(); replacement.photo = nil; replacement.point = nil; replacement.plantState = nil
        do { try store.saveObservationDraft(replacement, archiveID: archiveID, letterID: letterID, digital: false) }
        catch { self.error = "草稿暂未保存：\(error.localizedDescription)"; return }
        draft = nil; capturedImage = nil; markedPoint = nil; plantState = nil
        saving = false
        go(to: .capture, forward: forward)
        if !store.isDemo { camera.activate() }
    }
    private func receive(_ image: UIImage, origin: V6PhotoOrigin) {
        guard !saving else { return }
        if let draft {
            let files = store.photoFiles
            Task { await V6PhotoStorage.discardDraft(draft.imagePath, files: files) }
        }
        draft = nil; plantState = nil; previewField = .reproductive
        self.capturedImage = image; self.origin = origin
        if origin != .camera { observedStageID = "" }
        camera.stop(); go(to: .compare)
        saving = true
        let captureMode = store.mode
        saveTask = Task {
            defer { saving = false }
            do {
                let path = origin == .example ? exampleAsset : try await V6PhotoStorage.saveAsync(image, files: store.photoFiles, sessionID: photoSessionID)
                try Task.checkCancellation()
                var photo = V6ObservationPhoto(origin: origin, imagePath: path, capturedAt: store.gardenNow)
                if intent == .free, let speciesID = archive?.recognition?.species.speciesId {
                    photo = try await store.analyzePlantStates([photo], speciesID: speciesID).first ?? photo
                }
                try Task.checkCancellation()
                if intent == .free, let archive, let plant {
                    plantState = .revisitDraft(archive: archive, photo: photo, previous: previous, plant: plant)
                    if let id = plantState?.preferredStageID, let stage = plant.twinStages?.first(where: { $0.id == id }) {
                        previewField = stage.dimension == "growth" ? .growth : stage.dimension == "leaf" ? .leaf : .reproductive
                    }
                    if organ.isEmpty { organ = "整株" }
                }
                let (_, stored) = try await store.withStoredPhotos([photo]) { photos in
                    guard store.mode == captureMode else { throw CancellationError() }
                    var value = makeDraft(); value.photo = photos[0]
                    try store.saveObservationDraft(value, archiveID: archiveID, letterID: letterID, digital: false)
                }
                draft = stored.first
            } catch is CancellationError { }
            catch { self.error = "照片草稿保存失败，请重试：\(error.localizedDescription)" }
        }
    }
    private func save() {
        guard let capturedImage, canSave, !saving else { return }
        speech.stop(); describing = false; saving = true
        let generation = UUID()
        let saveMode = store.mode
        saveGeneration = generation
        saveTask = Task {
            defer { if saveGeneration == generation { saving = false } }
            do {
                if draft == nil {
                    let path = origin == .example ? exampleAsset : try await V6PhotoStorage.saveAsync(capturedImage, files: store.photoFiles, sessionID: photoSessionID)
                    try Task.checkCancellation()
                    draft = V6ObservationPhoto(origin: origin, imagePath: path, capturedAt: store.gardenNow)
                }
                guard let draft else { return }
                let speciesID = archive?.recognition?.species.speciesId ?? archive?.species.flatMap(store.content.plant).flatMap { $0.modelIDs.count == 1 ? $0.modelIDs.first : nil }
                let scope: V6PlantPhotoScope = organ == "整株" ? .wholePlant : .organDetail
                let annotated: [V6ObservationPhoto]
                if intent == .free { annotated = [draft] }
                else if let speciesID { annotated = try await store.analyzePlantStates([draft], speciesID: speciesID, scope: scope) }
                else { annotated = [draft] }
                try Task.checkCancellation()
                var confirmedState = intent == .free ? plantState : nil
                if let plant {
                    confirmedState?.preferredStageID = plantState?.revisitPreviewStageID(for: plant, focusing: previewField)
                }
                confirmedState?.confirmedAt = store.gardenNow
                let (_, stored) = try await store.withStoredPhotos(annotated) {
                    guard store.mode == saveMode else { throw CancellationError() }
                    try store.saveRevisit($0[0], archiveID: archiveID, note: observationNote, change: intent == .free ? "自由观察" : change, intent: intent, letterID: letterID, markedPoint: markedPoint, organ: organ, observedStageID: intent != .free && origin == .camera && canSaveStage && !observedStageID.isEmpty ? observedStageID : nil, confirmedState: confirmedState)
                }
                self.draft = stored.first
                V6SoundEffects.shared.play(.success)
                go(to: .saved)
            } catch is CancellationError { return }
            catch { self.error = "保存失败：\(error.localizedDescription)" }
        }
    }
    private func makeDraft() -> V6ObservationDraft {
        .init(note: note, outcome: change, organ: organ, point: markedPoint, photo: draft, stageID: observedStageID.isEmpty ? nil : observedStageID, confirmedSamePlant: samePlantConfirmed, plantState: plantState, plantStatePreviewField: previewField)
    }
    private func persistDraft() {
        guard restored, step != .saved, !saving, archive != nil else { return }
        do { try store.saveObservationDraft(makeDraft(), archiveID: archiveID, letterID: letterID, digital: false) }
        catch { self.error = "草稿暂未保存：\(error.localizedDescription)" }
    }
    private func restoreDraft() {
        guard !restored else { return }; restored = true
        guard let saved = store.observationDraft(archiveID: archiveID, letterID: letterID, digital: false) else { return }
        note = saved.note; change = saved.outcome; organ = saved.organ; markedPoint = saved.point; observedStageID = saved.stageID ?? ""
        samePlantConfirmed = saved.confirmedSamePlant == true
        plantState = saved.plantState; previewField = saved.plantStatePreviewField ?? .reproductive
        if let photo = saved.photo {
            let image = photo.origin == .example ? UIImage(named: photo.imagePath) : store.photoURL(photo).flatMap { UIImage(contentsOfFile: $0.path) }
            if let image {
                capturedImage = image; origin = photo.origin; draft = photo
                if intent == .free, plantState == nil, let archive, let plant {
                    plantState = .revisitDraft(archive: archive, photo: photo, previous: previous, plant: plant)
                }
                if intent == .free && organ.isEmpty { organ = "整株" }
            }
            else { error = "上次的照片暂时无法读取，描述已保留，可以重新拍摄。" }
        }
    }
    private func go(to next: Step, forward: Bool = true) {
        if step != next && next != .saved { V6SoundEffects.shared.play(.page) }
        goesForward = forward; withAnimation(V6Motion.drawer(reduceMotion: reduceMotion)) { step = next } }
    private func goBack() {
        speech.stop(); describing = false
        switch step {
        case .introduction: returnToSource()
        case .capture: camera.stop(); go(to: .introduction, forward: false)
        case .compare:
            persistDraft(); go(to: .capture, forward: false)
            if !store.isDemo { camera.activate() }
        case .saved: onArchive(archiveID)
        }
    }
    private func returnToSource() {
        camera.stop(); speech.stop(); persistDraft()
        if let onExit { onExit() } else if let navigateBack { navigateBack() } else { dismiss() }
    }
}

/// Speech is an input method for the child's description; it never invents a finding.
@MainActor
final class V6ObservationSpeech: ObservableObject {
    @Published var text = ""
    @Published var recording = false
    @Published var error: String?
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var generation = UUID()
    private var hasTap = false
    func start() async {
        stop(); error = nil
        let token = UUID(); generation = token
        let authorization = await withCheckedContinuation { continuation in SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) } }
        guard generation == token else { return }
        let microphone = await AVAudioApplication.requestRecordPermission()
        guard generation == token else { return }
        guard authorization == .authorized && microphone else { error = "请在系统设置中允许麦克风与语音识别，也可以直接输入。"; return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN")), recognizer.isAvailable else { error = "语音识别暂时不可用，可以直接输入。"; return }
        do {
            V6SoundEffects.shared.suspendForRecording()
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true)
            let request = SFSpeechAudioBufferRecognitionRequest(); self.request = request
            request.shouldReportPartialResults = true
            let input = engine.inputNode
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in request.append(buffer) }
            hasTap = true
            engine.prepare(); try engine.start(); recording = true; text = ""
            task = recognizer.recognitionTask(with: request) { [weak self] result, failure in
                Task { @MainActor in
                    guard let self, self.generation == token else { return }
                    if let result { self.text = result.bestTranscription.formattedString }
                    if failure != nil || result?.isFinal == true { self.stop() }
                }
            }
        } catch { stop(); self.error = "录音未能开始，可以直接输入。" }
    }
    func stop() {
        generation = UUID(); recording = false
        engine.stop()
        if hasTap { engine.inputNode.removeTap(onBus: 0); hasTap = false }
        request?.endAudio(); task?.cancel(); task = nil; request = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        V6SoundEffects.shared.resumeAfterRecording()
    }
}
