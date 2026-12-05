import SwiftUI

/// Page 10 keeps model stages separate from photographed encounters.
enum V6RevisitIntent: String, Codable, Hashable {
    case free, leafColor, fruit, flower, newLeaf, seedhead
    var title: String {
        switch self {
        case .free: "自由回访"
        case .leafColor: "核对叶色"
        case .fruit: "观察繁殖部位"
        case .flower: "观察花与花芽"
        case .newLeaf: "观察新旧叶"
        case .seedhead: "观察花头与果序"
        }
    }
}

struct V6ObservationPoint: Codable, Equatable {
    var x: Double
    var y: Double
    var label: String
}

extension V6PlantArchive {
    var plantName: String { recognition?.species.chineseName ?? species.flatMap(V6GardenObjectKind.init(rawValue:))?.title ?? "植物" }

    /// Keep the whole-plant encounter for counting, and use its saved detail
    /// photo when comparing leaves or showing the notebook's photo card.
    func detailPhoto(for encounter: V6ObservationPhoto) -> V6ObservationPhoto? {
        guard let group = encounter.recognitionGroupID else { return nil }
        return photos.filter { $0.recognitionGroupID == group && ($0.evidenceRound ?? 0) > 0 }
            .max { $0.capturedAt < $1.capturedAt }
    }

    var leafReferencePhoto: V6ObservationPhoto? {
        let leaf = photos.filter {
            ($0.evidenceRound ?? 0) > 0 || $0.observationOrgan?.contains("叶") == true || $0.markedPoint?.label.contains("叶") == true ||
            $0.observedChange?.contains("叶") == true ||
            ["V6GinkgoExampleLeaf", "V6GinkgoExamplePhoto", "V6GinkgoAutumnPhoto"].contains($0.imagePath)
        }.max { $0.capturedAt < $1.capturedAt }
        if let leaf { return leaf }
        // Older demo archives only stored the whole-plant asset; their leaf
        // photograph is the same built-in evidence used by the exploration.
        guard isExample, species == "ginkgo", let encounter = observationPhotos.last else { return nil }
        return .init(id: encounter.id, origin: .example, imagePath: "V6GinkgoExampleLeaf", capturedAt: encounter.capturedAt)
    }

    func referencePhoto(for organs: [String]) -> V6ObservationPhoto? {
        if organs.contains(where: { $0.contains("叶") }) { return leafReferencePhoto }
        return photos.filter { photo in
            guard let organ = photo.observationOrgan ?? photo.markedPoint?.label else { return false }
            return organs.contains { organ.contains($0) || $0.contains(organ) }
        }.max { $0.capturedAt < $1.capturedAt }
    }
}

extension V6ExperienceStore {
    func letter(for archiveID: UUID) -> V6GardenLetter? {
        letters.first { $0.archiveID == archiveID && task(forLetter: $0.id)?.isOpen == true }
            ?? letters.first { $0.archiveID == archiveID }
    }
    func isVirtualRevisitCompleted(_ id: UUID) -> Bool { current.modelObservations?[id]?.isEmpty == false }
    func isRealRevisitCompleted(_ id: UUID) -> Bool { current.resolvedLetterRecords?[id] != nil }
    func isLetterResolved(_ id: UUID) -> Bool { isVirtualRevisitCompleted(id) || isRealRevisitCompleted(id) }
}

enum V6GinkgoObservation {
    private static var task: V6TaskDefinition? { V6ContentCatalog.shared.task("ginkgo-leaf-color") }
    static var finding: String { task?.finding ?? "叶色发生了变化" }
    static var knowledge: String { task?.knowledge ?? "" }
    static var companionExplanation: String { task?.companionExplanation ?? "" }
    static var realRevisitKnowledge: String { task?.realRevisitKnowledge ?? "" }
}

struct V6JourneyArtwork: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let archive: V6PlantArchive?
    var stage: Double = 0
    var overview = false
    var speciesID: String? = nil
    private var definition: V6PlantDefinition? {
        (speciesID ?? archive?.species).flatMap { V6ContentCatalog.shared.plant($0) }
    }
    var body: some View {
        ZStack {
            artwork.transition(.opacity)
        }
        .animation(V6Motion.twinStage(reduceMotion: reduceMotion), value: stage)
        .animation(V6Motion.twinStage(reduceMotion: reduceMotion), value: overview)
    }
    @ViewBuilder private var artwork: some View {
        if !overview, let stages = definition?.twinStages, !stages.isEmpty {
            GeometryReader { viewport in
                let anchors = stages.map { $0.groundAnchor ?? [180,360] }
                let placement = V6TwinStagePlacement(width:viewport.size.width,height:viewport.size.height,anchors:anchors)
                ZStack(alignment:.topLeading) {
                // Consecutive stages can share a tree and add a fruit overlay.
                // Draw that shared base once so it does not dim during blending.
                ForEach(Array(baseArtworks.enumerated()), id: \.offset) { _, artwork in
                    positioned(artwork,anchor:stages.first(where: { $0.artwork == artwork })?.groundAnchor ?? [180,360],placement:placement)
                        .opacity(stages.enumerated().reduce(0.0) { weight, entry in
                        weight + (entry.element.artwork == artwork ? max(0, 1 - abs(stage - Double(entry.offset))) : 0)
                    })
                }
                ForEach(Array(stages.enumerated()), id: \.element.id) { index, item in
                    if let overlay = item.overlay {
                        positioned(overlay,anchor:item.groundAnchor ?? [180,360],placement:placement)
                            .opacity(stage >= Double(index) - 0.5 && stage < Double(index) + 0.5 ? 1 : 0)
                    }
                }
                }.frame(width:viewport.size.width,height:viewport.size.height)
                    .animation(V6Motion.twinStage(reduceMotion:reduceMotion),value:stage)
            }.allowsHitTesting(false)
        } else if overview && definition?.hasTwinTimeline == true {
            VStack(spacing:12) {
                Image(systemName:"leaf").font(.system(size:64,weight:.light))
                Text("等待阶段记录").font(.subheadline)
            }.foregroundStyle(V6ProfileStyle.teal).frame(maxWidth:.infinity,maxHeight:.infinity)
        } else if let overview = definition?.twinAssets["overview"] {
            resource(overview)
        } else { Image(systemName: "leaf").resizable().scaledToFit().foregroundStyle(.green) }
    }
    private func positioned(_ artwork:V6ContentResource,anchor:[Double],placement:V6TwinStagePlacement) -> some View {
        let origin = placement.origin(anchor:anchor)
        return resource(artwork).frame(width:360 * placement.scale,height:400 * placement.scale)
            .position(x:origin.x + 180 * placement.scale,y:origin.y + 200 * placement.scale)
    }
    private var baseArtworks: [V6ContentResource] {
        (definition?.twinStages ?? []).reduce(into: []) { artworks, item in
            if !artworks.contains(item.artwork) { artworks.append(item.artwork) }
        }
    }
    @ViewBuilder private func resource(_ resource: V6ContentResource) -> some View {
        if let asset = resource.asset { Image(asset).resizable().scaledToFit() }
        else { Image(systemName: resource.symbol ?? "leaf").resizable().scaledToFit().foregroundStyle(.green) }
    }
}

/// A planted garden twin exposes only acquired/current stages, never the catalog.
struct V6StageReferencePage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let species: V6GardenObjectKind
    @State private var selected = 0
    private var stages: [V6PlantDefinition.TwinStage] { species.definition?.twinStages ?? [] }
    private var access: V6TwinStageAccess { store.twinStageAccess(gardenKind:species) }
    private var selectedIndex: Int {
        if stages.indices.contains(selected), access.stageIDs.contains(stages[selected].id) { return selected }
        return stages.firstIndex { $0.id == access.currentStageID } ?? -1
    }
    private var stage: V6PlantDefinition.TwinStage? { stages.indices.contains(selectedIndex) ? stages[selectedIndex] : nil }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "\(species.title) · 数字分身")
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if access.stageIDs.isEmpty {
                        ContentUnavailableView("还没有这株植物",systemImage:"leaf",description:Text("获得植物后，它的分身会出现在这里。"))
                    } else {
                    V6JourneyArtwork(archive:nil,stage:Double(max(0,selectedIndex)),overview:stage == nil,speciesID:species.rawValue)
                        .frame(height: 340).frame(maxWidth: .infinity)
                        .accessibilityLabel("\(species.title) · \(stage?.label ?? "数字分身")")
                    Text("数字分身 · \(stage?.label ?? "外形总览")").font(.title3.bold())
                    Text(access.basis + "。后续阶段会随当地节律开放。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))], spacing: 10) {
                        ForEach(Array(stages.enumerated()).filter { access.stageIDs.contains($0.element.id) }, id: \.element.id) { index, item in
                            Button {
                                withAnimation(V6Motion.controls(reduceMotion:reduceMotion)) { selected = index }
                            } label: {
                                Text(item.label).font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 48)
                                    .background(index == selected ? V6ProfileStyle.ink : .white, in: RoundedRectangle(cornerRadius: 14))
                                    .foregroundStyle(index == selected ? .white : V6ProfileStyle.ink)
                            }.accessibilityAddTraits(index == selected ? .isSelected : [])
                        }
                    }
                    if stage?.referenceOnly == true {
                        Text("是否出现这个部位，需要该株的现场证据；并非每株植物都会出现。")
                            .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    }
                    }
                }.padding(24)
            }
        }.foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.mint.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar).buttonStyle(V6PressFeedbackStyle())
            .onAppear { selected = stages.firstIndex { $0.id == access.currentStageID } ?? 0 }
            .onChange(of:access.currentStageID) { _, id in
                withAnimation(V6Motion.controls(reduceMotion:reduceMotion)) { selected = stages.firstIndex { $0.id == id } ?? 0 }
            }
    }
}

struct V6TwinPage: View {
    @AppStorage("plantquest.observation.notifications") private var observationNotifications = false
    @State private var notificationRequestRunning = false
    @EnvironmentObject private var store: V6ExperienceStore
    let archiveID: UUID
    let onMemoryTree: () -> Void
    let onGrowth: () -> Void
    let onLetter: (UUID) -> Void
    let onRevisit: () -> Void
    var onBack: (() -> Void)?
    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == archiveID } }
    private var definition: V6PlantDefinition? { archive.flatMap { $0.species.flatMap { V6ContentCatalog.shared.plant($0) } } }
    private var letter: V6GardenLetter? { store.letter(for: archiveID) }
    private var access: V6TwinStageAccess { store.twinStageAccess(archiveID:archiveID) }
    private var displayedStageIndex: Int? { definition?.twinStages?.firstIndex { $0.id == access.currentStageID } }
    private var displayBasis: String { access.basis }
    private var observationSummary: V6TwinObservationSummary {
        .init(topics: store.observationTopics(for: archiveID),
              windows: store.current.continuousTwinStates?[archiveID]?.windows ?? [], now: store.gardenNow)
    }
    private var completedTopicIDs: Set<String> {
        Set((store.current.taskInstances ?? []).filter {
            $0.archiveID == archiveID && ($0.realRecordID != nil || $0.virtualFinding != nil)
        }.map { $0.definition.id })
    }
    private var openTopicIDs: Set<String> {
        Set((store.current.taskInstances ?? []).filter { $0.archiveID == archiveID && $0.isOpen }.map { $0.definition.id })
    }
    private func selectObservationTopic(_ id: String) {
        do { onLetter(try store.requestObservation(archiveID: archiveID, definitionID: id)) }
        catch { store.feedback = error.localizedDescription }
    }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "\(archive?.plantName ?? "植物")的分身", onBack: onBack)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ZStack(alignment: .topLeading) {
                        Circle().fill(.white.opacity(0.65)).frame(width: 277, height: 277).frame(maxWidth: .infinity)
                        Button(action: onGrowth) {
                            V6JourneyArtwork(archive: archive, stage: Double(displayedStageIndex ?? 0), overview: displayedStageIndex == nil)
                                .frame(width: 279, height: 311).frame(maxWidth: .infinity)
                        }.buttonStyle(V6FullAreaButtonStyle()).accessibilityLabel(definition?.hasTwinTimeline == true ? "查看分身阶段" : "查看分身总览")
                        Circle().fill(V6ProfileStyle.yellow).frame(width: 58, height: 58).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 20)
                        Text(displayBasis).font(.system(size: 11, weight: .bold)).padding(10).background(.white, in: Capsule()).padding(.top, 28)
                    }.padding(.top, 22)
                    if let letter {
                        Button { onLetter(letter.id) } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(store.isLetterResolved(letter.id) ? "已回应的来信" : "植物来信", systemImage: "envelope.badge")
                                    .font(.headline).foregroundStyle(V6ProfileStyle.teal)
                                HStack(alignment: .top, spacing: 12) {
                                    Text(letter.definition?.observationGuide.question ?? "看看它现在的样子")
                                        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right").font(.caption.bold())
                                }
                            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                                .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20))
                        }
                    }
                    Button(action: onGrowth) {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack { Text(definition?.hasTwinTimeline == true ? "分身阶段" : "分身总览").font(.system(size: 15, weight: .bold)); Spacer(); Text("去观察  ›").font(.system(size: 13, weight: .bold)).foregroundStyle(.green) }
                            if definition?.hasTwinTimeline == true {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach((definition?.twinStages ?? []).filter { access.stageIDs.contains($0.id) }) { item in
                                            Text(item.label).font(.caption.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 8)
                                                .background(item.id == access.currentStageID ? V6ProfileStyle.mint : V6ProfileStyle.paper, in: Capsule())
                                        }
                                    }
                                }
                            } else {
                                Text(definition?.observationTip ?? "观察植物的外形，把发现记在手帐里。")
                                    .font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted)
                            }
                        }.padding(18).frame(maxWidth: .infinity).background(.white, in: RoundedRectangle(cornerRadius: 20))
                    }
                    if let archive, archive.isBoundToRealPlant {
                        DisclosureGroup("回访提醒设置") {
                            VStack(alignment: .leading, spacing: 14) {
                            Picker("这株植物所在城市", selection: Binding(get: { archive.observationCity ?? "" }, set: { city in
                                do { try store.updateObservationSettings(archiveID: archiveID, city: city.isEmpty ? nil : city, paused: archive.pausesObservationInvitations == true) }
                                catch { store.feedback = error.localizedDescription }
                            })) {
                                Text("暂不设置").tag("")
                                Text("杭州").tag("杭州市")
                                Text("上海").tag("上海市")
                            }
                            if archive.observationCityInferred == true {
                                Text("城市沿用建档时的选择，请核对这株植物的所在地。")
                                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            }
                            Toggle("接收这株植物的回访邀请", isOn: Binding(get: { archive.pausesObservationInvitations != true }, set: { enabled in
                                do { try store.updateObservationSettings(archiveID: archiveID, city: archive.observationCity, paused: !enabled) }
                                catch { store.feedback = error.localizedDescription }
                            }))
                            Toggle("在手机上接收复访提醒", isOn: Binding(get: { observationNotifications }, set: { enabled in
                                if !enabled { observationNotifications = false; return }
                                notificationRequestRunning = true
                                Task {
                                    defer { notificationRequestRunning = false }
                                    do {
                                        observationNotifications = try await V6ObservationNotifications.requestPermission()
                                        if !observationNotifications { store.feedback = "可在系统设置中允许探植记发送通知。" }
                                    } catch { store.feedback = "通知暂时无法开启，请稍后重试。" }
                                }
                            })).disabled(notificationRequestRunning)
                            Text("手机提醒用于已排期的近期观察；再次打开 App 会按新天气更新。")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            Text("城市帮助选择观察时间；花期、叶色以这株植物的现场记录为准。未设置城市，也可以主动观察。")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            }
                        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 20))
                    }
                    if let archive, archive.isBoundToRealPlant {
                        V6TwinObservationSections(archive: archive, plant: definition, summary: observationSummary,
                            timeline: store.current.continuousTwinStates?[archiveID],
                            openTopicIDs: openTopicIDs,
                            completedTopicIDs: completedTopicIDs,
                            weather: archive.observationCity.flatMap { store.observationWeather[$0] },
                            now: store.gardenNow, onSelectTopic: selectObservationTopic, onMemoryTree: onMemoryTree)
                    } else {
                        Button(action: onMemoryTree) {
                            Label("它的手帐", systemImage: "book.closed").font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).padding(18)
                                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                        }
                    }
                }.padding(.horizontal, 24).padding(.bottom, 18)
            }
            HStack(spacing: 13) {
                if let letter, !store.isLetterResolved(letter.id) {
                    V6PageButton(title: "回应来信") { onLetter(letter.id) }
                }
                Button(action: onRevisit) {
                    Text("自由回访").font(.system(size: 17, weight: .bold)).frame(maxWidth: .infinity, minHeight: 58)
                        .background(letter != nil && !store.isLetterResolved(letter!.id) ? V6ProfileStyle.mint : V6ProfileStyle.ink, in: RoundedRectangle(cornerRadius: 13))
                        .foregroundStyle(letter != nil && !store.isLetterResolved(letter!.id) ? V6ProfileStyle.ink : .white)
                        .overlay { RoundedRectangle(cornerRadius: 13).stroke(V6ProfileStyle.ink.opacity(0.25), lineWidth: 1) }
                }
            }.padding(.horizontal, 24).padding(.vertical, 14)
        }.foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.mint.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar).buttonStyle(V6PressFeedbackStyle())
    }
}

struct V6GrowthTimelinePage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let archiveID: UUID
    var letterID: UUID?
    let onTwin: () -> Void
    let onMemoryTree: () -> Void
    let onRevisit: (V6RevisitIntent, UUID) -> Void
    @State private var stage = 0.0
    @State private var finding = ""
    @State private var organ = ""
    @State private var helpCount = 0
    @State private var error: String?
    @State private var restored = false
    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == archiveID } }
    private var definition: V6PlantDefinition? { archive?.species.flatMap { V6ContentCatalog.shared.plant($0) } }
    private var stages: [V6PlantDefinition.TwinStage] { definition?.twinStages ?? [] }
    private var access: V6TwinStageAccess { store.twinStageAccess(archiveID:archiveID) }
    private var index: Int {
        let requested = Int(stage.rounded())
        if stages.indices.contains(requested), access.stageIDs.contains(stages[requested].id) { return requested }
        return stages.firstIndex { $0.id == access.currentStageID } ?? -1
    }
    private var currentStage: V6PlantDefinition.TwinStage? { stages.indices.contains(index) ? stages[index] : nil }
    private var letter: V6GardenLetter? { store.letters.first { $0.id == letterID && $0.archiveID == archiveID } }
    private var guide: V6ObservationGuide { letter?.definition?.observationGuide ?? .free }
    private var hasDiscovery: Bool { letterID.map(store.isVirtualRevisitCompleted) ?? false }
    private var draftFingerprint: String { "\(index)|\(finding)|\(organ)" }
    private var observationTarget: String? {
        guard let letter else { return nil }
        let candidates = [store.task(forLetter: letter.id)?.suggestedStageID, currentStage?.id].compactMap { $0 }
        return candidates.first { store.canRecordVirtualStage($0, archiveID: archiveID, letterID: letter.id) }
    }
    private var canObserve: Bool {
        guard let letter else { return false }
        return !store.isLetterResolved(letter.id) && observationTarget != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "\(archive?.plantName ?? "植物") · 分身阶段", onBack: onTwin)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(archive?.nickname ?? "植物档案").font(.subheadline.bold())
                    ZStack(alignment: .topLeading) {
                        Circle().fill(.white.opacity(0.65)).frame(width: 277, height: 277).frame(maxWidth: .infinity)
                        V6JourneyArtwork(archive:archive,stage:Double(max(0,index)),overview:currentStage == nil)
                            .frame(height: 305).frame(maxWidth: .infinity)
                        Text("数字分身 · \(currentStage?.label ?? "外形总览")")
                            .font(.caption.bold()).padding(10).background(.white, in: Capsule())
                    }.accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(archive?.plantName ?? "植物")的\(currentStage?.label ?? "总览")数字分身")
                    Text("\(access.basis)。已开放阶段可以回看，后续变化将随当地节律与现场记录开放。")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    if !stages.isEmpty {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(Array(stages.enumerated()).filter { access.stageIDs.contains($0.element.id) }, id: \.element.id) { number, item in
                                    Button {
                                        withAnimation(V6Motion.twinStage(reduceMotion: reduceMotion)) { stage = Double(number) }
                                    } label: {
                                        Text(item.label).font(.subheadline.bold()).padding(.horizontal, 14).frame(minHeight: 44)
                                            .background(number == index ? V6ProfileStyle.ink : .white, in: Capsule())
                                            .foregroundStyle(number == index ? .white : V6ProfileStyle.ink)
                                    }.accessibilityAddTraits(number == index ? .isSelected : [])
                                }
                            }
                        }.scrollIndicators(.hidden)
                    }
                    if currentStage?.referenceOnly == true {
                        Text("分身展示了这个部位的样子，它是否出现，还等你去现场看看。")
                            .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    }
                    if let letter {
                        if let saved = store.current.modelObservations?[letter.id] {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("数字观察已完成").font(.headline)
                                if let context = store.current.modelObservationContexts?[letter.id] {
                                    Text("观察部位 · \(context.organ)").font(.caption.bold())
                                }
                                Text("我的发现 · \(saved)")
                                Text(letter.definition?.knowledge ?? "").font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                        } else if canObserve {
                            observationForm
                        } else if !store.isLetterResolved(letter.id), store.canRespondToObservation(letter.id) {
                            Text("这次来信的观察画面尚未开放，可以先去现场记录真实状态。")
                                .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                            if let id = guide.modelStageIDs.last(where:{ access.stageIDs.contains($0) }),
                               let i = stages.firstIndex(where:{ $0.id == id }) {
                            Button("查看本次观察画面") {
                                withAnimation(V6Motion.controls(reduceMotion:reduceMotion)) { stage = Double(i) }
                            }.frame(minHeight: 44)
                            }
                        }
                        if store.canRespondToObservation(letter.id) {
                            if hasDiscovery {
                                VStack(alignment: .leading, spacing: 12) {
                                    Label("分身观察完成，再去现场看看吧！", systemImage: "camera.fill").font(.headline)
                                    Text("找到档案里的同一株植物，拍照记录真实变化，可以获得更多积分。")
                                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                                    V6PageButton(title: "去现场看看，记录新发现") { onRevisit(letter.target, letter.id) }
                                }.padding(18).background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 20))
                                .transition(.opacity.combined(with: .offset(y: 8)))
                            } else {
                                V6PageButton(title: "直接去现场看看") { onRevisit(letter.target, letter.id) }
                            }
                        }
                    }
                    Button(action: onMemoryTree) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("它的手帐  ›").font(.headline)
                            Text("真实照片与发现，都留在这里").font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
                            .background(.white, in: RoundedRectangle(cornerRadius: 20))
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(.red) }
                }.padding(24)
            }
            V6PageButton(title: "回到分身", action: onTwin).padding(.horizontal, 24).padding(.vertical, 12)
        }.foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.mint.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar).buttonStyle(V6PressFeedbackStyle())
            .animation(V6Motion.guidance(reduceMotion: reduceMotion), value: hasDiscovery)
            .onAppear {
                restoreDraft()
                if let letterID { do { try store.beginObservation(letterID: letterID) } catch { self.error = error.localizedDescription } }
            }
            .onDisappear {
                persistDraft()
                if let letterID { do { try store.pauseObservation(letterID: letterID) } catch { store.feedback = error.localizedDescription } }
            }
            .onChange(of: scenePhase) { _, phase in if phase != .active { persistDraft() } }
            .onChange(of:access.currentStageID) { _, id in
                withAnimation(V6Motion.controls(reduceMotion:reduceMotion)) {
                    stage = Double(stages.firstIndex { $0.id == id } ?? 0)
                }
            }
            .task(id: draftFingerprint) {
                do { try await Task.sleep(for: .milliseconds(350)); try Task.checkCancellation(); persistDraft() }
                catch { }
            }
    }

    private var observationForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(guide.question).font(.headline)
            Picker("观察部位", selection: $organ) {
                Text("请选择部位").tag("")
                ForEach(guide.organs, id: \.self) { Text($0).tag($0) }
            }.tint(V6ProfileStyle.ink)
            TextField(guide.expressionPrompt, text: $finding, axis: .vertical).lineLimit(3...5)
                .onChange(of: finding) { _, value in if value.count > 240 { finding = String(value.prefix(240)) } }
            ForEach(Array(guide.helpSteps.prefix(helpCount).enumerated()), id: \.offset) { _, hint in
                Text(hint).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
            }
            if helpCount < guide.helpSteps.count {
                Button("请伙伴提示一下") { helpCount += 1 }.frame(minHeight: 44)
            }
            V6PageButton(title: "保存分身发现") {
                do {
                    try store.saveTwinObservation(archiveID: archiveID, finding: finding, letterID: letterID,
                                                  organ: organ, stageID: observationTarget)
                    error = nil
                } catch { self.error = error.localizedDescription }
            }.disabled(organ.isEmpty || finding.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 20))
    }

    private func restoreDraft() {
        guard !restored else { return }; restored = true
        if let draft = store.observationDraft(archiveID: archiveID, letterID: letterID, digital: true) {
            finding = draft.note; organ = draft.organ
            if let i = stages.firstIndex(where: { $0.id == draft.stageID && access.stageIDs.contains($0.id) }) { stage = Double(i) }
        } else if let id = letterID.flatMap({ store.task(forLetter: $0)?.suggestedStageID }) ?? guide.modelStageIDs.last,
                  let i = stages.firstIndex(where: { $0.id == id && access.stageIDs.contains($0.id) }) {
            stage = Double(i)
        } else if let i = stages.firstIndex(where: { $0.id == access.currentStageID }) {
            stage = Double(i)
        }
    }

    private func persistDraft() {
        guard restored, let letter, !store.isLetterResolved(letter.id) else { return }
        do {
            try store.saveObservationDraft(.init(note: finding, organ: organ, stageID: currentStage?.id),
                                            archiveID: archiveID, letterID: letter.id, digital: true)
        } catch { self.error = "草稿暂未保存：\(error.localizedDescription)" }
    }
}

struct V6JourneyLetterPage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var isOpening = true
    let letterID: UUID
    let onGrowth: () -> Void
    let onRevisit: (V6RevisitIntent, UUID) -> Void
    let onRecord: () -> Void
    private var letter: V6GardenLetter? { store.letters.first { $0.id == letterID } }
    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == letter?.archiveID } }
    private var task: V6TaskInstance? { store.task(forLetter: letterID) }
    private var available: Bool { store.canRespondToObservation(letterID) }
    private var status: String {
        if realCompleted { return "已保存现场记录" }
        if task?.skippedAt != nil { return "这次已跳过 · 可以自由回访" }
        if task?.expiredAt != nil || (task?.expiresAt ?? .distantFuture) <= store.gardenNow { return "本次邀请已结束 · 可以自由回访" }
        return virtualCompleted ? "已完成数字观察 · 可追加现场记录" : "待观察"
    }
    private var virtualCompleted: Bool { store.isVirtualRevisitCompleted(letterID) }
    private var realCompleted: Bool { store.isRealRevisitCompleted(letterID) }
    private var canObserveModel: Bool {
        guard let letter, let definition = letter.definition, let species = archive?.species, let plant = V6ContentCatalog.shared.plant(species) else { return false }
        let ids = Set((plant.twinStages ?? []).map(\.id))
        return !definition.observationGuide.modelStageIDs.isEmpty
            && Set(definition.observationGuide.modelStageIDs).isSubset(of: ids)
    }
    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "植物来信")
            if isOpening {
                V6LetterOpeningView { isOpening = false }
                    .transition(.opacity)
            } else {
                letterContent.transition(.opacity)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar).buttonStyle(V6PressFeedbackStyle())
        .task(id: isOpening) {
            guard !isOpening, !Task.isCancelled else { return }
            do { try store.readLetter(letterID) } catch { store.feedback = error.localizedDescription }
        }
    }

    private var letterContent: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(archive?.nickname ?? "植物档案").font(.headline)
                    Text(archive?.locationHint ?? "对照旧照片，找到同一株植物").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    Text(status)
                        .font(.caption.bold()).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(V6ProfileStyle.mint, in: Capsule())
                    Text(letter?.definition?.letter.title ?? "看看植物带来的线索").font(.system(size: 26, weight: .bold))
                    Text((letter?.definition?.letter.body ?? "").replacingOccurrences(of:"物种参考画面",with:"数字分身")).lineSpacing(6)
                    if let basis = task?.triggerBasis {
                        Text("为什么现在来信 · \(basis)").font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    }
                    if let expiry = task?.expiresAt {
                        Text("本次邀请至 \(expiry.addingTimeInterval(-1).formatted(date: .abbreviated, time: .omitted))，错过也没关系。")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    if let photo = letter?.photo {
                        V6ObservationImage(photo: photo).frame(height: 190).clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                        Text("\(photo.origin == .example ? "教学示例" : "初见记录") · \(photo.capturedAt.formatted(date: .abbreviated, time: .omitted))")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    Text("看看数字分身，再去现场找找变化。没有明显变化，也可以如实说。")
                        .font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                    if let finding = store.current.modelObservations?[letterID] {
                        Text("我的数字发现 · \(finding)").font(.subheadline.bold())
                    }
                }.padding(24)
            }
            VStack(spacing: 12) {
                if realCompleted {
                    V6PageButton(title: "查看现场回访记录", action: onRecord)
                } else if available {
                    if canObserveModel {
                        V6PageButton(title: virtualCompleted ? "再次查看分身" : "观察分身", action: onGrowth)
                    }
                    if let letter {
                        Button { onRevisit(letter.target, letter.id) } label: {
                            Text(virtualCompleted ? "追加现场回访（可选）" : "去现场看看")
                                .font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                    }
                    if task?.isOpen == true {
                        Button("这次先跳过") {
                            do { try store.skipObservation(letterID: letterID) } catch { store.feedback = error.localizedDescription }
                        }.frame(minHeight: 44).foregroundStyle(V6ProfileStyle.muted)
                    }
                } else {
                    V6PageButton(title: "查看手帐", action: onRecord)
                }
            }.padding(24)
        }
    }
}
