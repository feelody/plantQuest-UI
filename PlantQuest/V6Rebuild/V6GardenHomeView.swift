import SwiftUI

private enum GardenTool: String, CaseIterable, Identifiable {
    case inspect, dig, water, fertilize, seeds, furniture, paving, move

    var id: Self { self }
    var title: String {
        switch self {
        case .inspect: "查看"
        case .dig: "开垦"
        case .water: "浇水"
        case .fertilize: "施肥"
        case .seeds: "种子"
        case .furniture: "家具"
        case .paving: "铺地"
        case .move: "移动"
        }
    }
    var asset: String {
        switch self {
        case .inspect: "GardenToolInspect"
        case .dig: "GardenToolDig"
        case .water: "GardenToolWater"
        case .fertilize: "GardenToolFertilize"
        case .seeds: "GardenToolSeeds"
        case .furniture: "GardenToolFurniture"
        case .paving: "GardenToolPaving"
        case .move: "GardenToolMove"
        }
    }
}

private enum GardenStatusDetail: String, Identifiable {
    case season = "季节详情", growth = "花园状态", points = "积分详情"
    var id: Self { self }
}

private struct GardenToolAnchorKey: PreferenceKey {
    static var defaultValue: [GardenTool: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [GardenTool: Anchor<CGRect>], nextValue: () -> [GardenTool: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct FreeExplorationAnchorKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private struct BirdStationAnchorKey: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

private enum FurnitureGuideTarget: Hashable { case bagItem, placedStool }
private struct FurnitureGuideAnchors: PreferenceKey {
    static var defaultValue: [FurnitureGuideTarget: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [FurnitureGuideTarget: Anchor<CGRect>], nextValue: () -> [FurnitureGuideTarget: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latest in latest })
    }
}
private enum FurnitureGuideStage { case bag, selectPlaced }

struct V6GardenHomeView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    let onExplore: () -> Void
    let onBook: () -> Void
    let onTwin: () -> Void
    let onTwinDetail: (UUID) -> Void
    let onProfile: () -> Void
    let onLetter: () -> Void
    let onOpenLetter: (UUID) -> Void
    let onJournal: (UUID?, UUID?) -> Void
    var isVisible = true

    @State private var mounted = false
    @State private var dismissedLetterIDs: Set<UUID> = []
    @State private var notifiedLetterIDs: Set<UUID> = []
    @State private var letterNoticeTrigger = 0

    @State private var digPlaybacks: [V6DigPlayback] = []
    @State private var activeTool: GardenTool = .inspect
    @State private var toolsOpen = false
    @State private var selectedKind: V6GardenObjectKind?
    @State private var selectedObject: V6GardenObject?
    @State private var movingID: UUID?
    @State private var showingBag = false
    @State private var showingMaterials = false
    @State private var showingShop = false
    @State private var shopOpensFurniture = false
    @State private var shopFocusedKind: V6GardenObjectKind?
    @State private var placedFurnitureHint: V6GardenObjectKind?
    @State private var objectTapCounts: [UUID: Int] = [:]
    @State private var activeBirdID: UUID?
    @State private var litLampIDs: Set<UUID> = []
    @State private var postponedShopGuide = false
    @State private var awaitingBirdShopTap = false
    @State private var companionDismissRequest = 0
    @State private var furnitureUnlocks: [V6GardenObjectKind] = []
    @State private var editingFence = false
    @State private var fenceDraft: V6FencePiece?
    @State private var selectedFenceKind: V6FenceKind = .straight
    @State private var selectedFenceAxis: V6FenceAxis = .column
    @State private var statusDetail: GardenStatusDetail?
    @State private var showsGardenWrapUp = false
    @State private var showsFreeExplorationGuide = false
    @State private var furnitureGuide: FurnitureGuideStage?
    @State private var guidedTool: GardenTool?
    @State private var selectedGround: V6GardenGround = .path
    @State private var dragging: GardenDrag?
    @GestureState private var activeMoveID: UUID?
    @GestureState private var digGestureActive = false
    @State private var digStroke = V6DigStroke()
    @State private var liftedID: UUID?
    @State private var moveSuccess = 0
    @State private var moveFailure = 0
    @State private var bagDrag: BagDrag?
    @State private var bagFrames: [V6GardenObjectKind: CGRect] = [:]
    @State private var bagPanelFrame = CGRect.zero
    @State private var sceneSize: CGSize?
    @State private var selectedPlantID: UUID?
    @State private var showingMerchant = false
    @State private var merchantPlacement: V6GardenObjectKind?
    @State private var careFeedback: V6CareResult?
    @State private var companionCareMessage: String?
    @State private var companionCareFeedbackID = UUID()
    @State private var carePlaybacks: [V6CarePlayback] = []
    @State private var showsBirdUnlock = false
    @State private var showsCompetitionTools = false
    @State private var showsFirstDigGuide = false
    @State private var showsDigHint = false
    @State private var showingEnvironmentInbox = false
    @State private var environmentLetterToOpen: UUID?
    @State private var showingEnvironmentHint = false
    @State private var dismissedFirstGardenGuideStep: V6FirstGardenGuideStep?
    /// The guide step actually on screen. It follows `visibleFirstGardenGuideStep` after a
    /// short pause, so a finished action settles before the next instruction slides in.
    @State private var revealedFirstGardenGuideStep: V6FirstGardenGuideStep?

    private let ink = Color(red: 0.07, green: 0.24, blue: 0.29)
    private let cream = Color(red: 1, green: 0.98, blue: 0.92)
    private let mint = Color(red: 0.85, green: 0.95, blue: 0.94)
    private let coral = Color(red: 1, green: 0.43, blue: 0.34)

    var body: some View {
        gardenWithInteractions
        .overlay(alignment: store.isCompetition ? .center : .top) { letterNotice }
        .animation(V6Motion.guidance(reduceMotion: reduceMotion), value: showsLetterNotice)
        .onChange(of: showsLetterNotice) { _, visible in
            guard visible, !pendingArrivalIDs.isSubset(of: notifiedLetterIDs) else { return }
            notifiedLetterIDs.formUnion(pendingArrivalIDs)
            letterNoticeTrigger += 1
            V6SoundEffects.shared.play(.notice)
            UIAccessibility.post(notification: .announcement, argument: "植物朋友来信啦，\(pendingArrivalIDs.count)封新来信。")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: letterNoticeTrigger)
    }

    private var gardenWithInteractions: some View {
        gardenContent
        .onAppear { mounted = true }
        .onDisappear {
            mounted = false
            revealedFirstGardenGuideStep = nil
            showsGardenWrapUp = false
            showsFreeExplorationGuide = false
            store.activeCareAnimationIDs.subtract(carePlaybacks.map(\.id))
            digPlaybacks = []; carePlaybacks = []
        }
        .onChange(of: store.gardenIdentity) { _, _ in
            digPlaybacks = []
            carePlaybacks = []
            postponedShopGuide = false
            awaitingBirdShopTap = false
            furnitureUnlocks = []
            showingShop = false
            showingMerchant = false
            merchantPlacement = nil
            showsBirdUnlock = false
            showsGardenWrapUp = false
            showsFreeExplorationGuide = false
            placedFurnitureHint = nil
            activeBirdID = nil
            litLampIDs = []
            objectTapCounts = [:]
            dismissedLetterIDs = []; notifiedLetterIDs = []
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { digPlaybacks = []; carePlaybacks = [] } }
        .onChange(of: reduceMotion) { _, _ in digPlaybacks = []; carePlaybacks = [] }
        .onChange(of: carePlaybacks.map(\.id)) { old, new in
            V6CarePlayback.updateActiveIDs(&store.activeCareAnimationIDs, previous: old, current: new)
        }
        .task(id: visibleFirstGardenGuideStep) {
            let step = visibleFirstGardenGuideStep
            guard step != revealedFirstGardenGuideStep else { return }
            if revealedFirstGardenGuideStep != nil {
                withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { revealedFirstGardenGuideStep = nil }
            }
            guard step != nil else { return }
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 150 : 650)) } catch { return }
            guard visibleFirstGardenGuideStep == step else { return }
            withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { revealedFirstGardenGuideStep = step }
        }
        .task(id: canPresentGardenWrapUp) {
            guard canPresentGardenWrapUp else { showsGardenWrapUp = false; return }
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 150 : 650)) }
            catch { return }
            guard canPresentGardenWrapUp else { return }
            withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) { showsGardenWrapUp = true }
        }
        .overlayPreferenceValue(GardenToolAnchorKey.self) { anchors in
            GeometryReader { geometry in
                if let tool = guidedTool, let anchor = anchors[tool] {
                    toolSpotlight(tool, frame: geometry[anchor], viewport: geometry.size)
                }
            }
        }
        .overlayPreferenceValue(FreeExplorationAnchorKey.self) { anchor in
            GeometryReader { geometry in
                if showsFreeExplorationGuide, isVisible, mounted, let anchor {
                    V6FurnitureSpotlight(target: geometry[anchor], viewport: geometry.size,
                        title: "轻点「拍照探索」",
                        detail: "选一株你感兴趣的植物，开始自己的第一次自由探索吧。",
                        onLater: {
                            guard store.acknowledgeGardenWrapUp() else { return }
                            showsFreeExplorationGuide = false
                        })
                        .accessibilityIdentifier("tutorial-free-exploration-highlight")
                }
            }
        }
        .animation(V6Motion.guidance(reduceMotion: reduceMotion), value: showsFreeExplorationGuide)
        .animation(V6Motion.controls(reduceMotion: reduceMotion), value: guidedTool)
        .overlayPreferenceValue(BirdStationAnchorKey.self) { anchor in
            GeometryReader { geometry in
                if shouldGuideBirdStation, let anchor {
                    birdStationGuide(frame: geometry[anchor], viewport: geometry.size)
                } else if activeBirdID != nil, let anchor {
                    birdShopInvitation(frame: geometry[anchor], viewport: geometry.size)
                }
            }
        }
        .overlayPreferenceValue(V6CompanionDismissAnchors.self) { anchors in
            GeometryReader { geometry in
                if isVisible, companionConversationAllowed, let bubble = anchors[.bubble] {
                    V6CompanionOutsideTapLayer(viewport: geometry.size,
                        preserved: [geometry[bubble]] + (anchors[.companion].map { [geometry[$0]] } ?? [])) {
                            companionDismissRequest += 1
                        }
                }
            }
        }
        .overlayPreferenceValue(FurnitureGuideAnchors.self) { anchors in
            GeometryReader { geometry in
                if isVisible, store.pendingRewards.isEmpty, let stage = furnitureGuide,
                   let target = furnitureGuideFrame(stage, anchors: anchors, geometry: geometry) {
                    V6FurnitureSpotlight(target: target, viewport: geometry.size,
                        title: furnitureGuideTitle(stage), detail: furnitureGuideDetail(stage), onLater: { furnitureGuide = nil })
                }
            }
        }
        .onChange(of: selectedKind) { _, kind in
            if kind == .stool, furnitureGuide == .bag { furnitureGuide = nil }
        }
        .onChange(of: movingID) { _, id in
            if id != nil, furnitureGuide == .selectPlaced { furnitureGuide = nil }
        }
        .onChange(of: bagDrag?.id) { _, id in
            // Once a drag starts, the entire lawn accepts the real gesture.
            if id != nil, bagDrag?.kind == .stool, furnitureGuide == .bag { furnitureGuide = nil }
        }
        .onChange(of: store.firstGardenGuideStep) { _, step in
            if step != .decorate && step != .moveFurniture { furnitureGuide = nil }
            if step == .moveFurniture { furnitureGuide = nil }
        }
        .animation(V6Motion.guidance(reduceMotion: reduceMotion), value: furnitureGuide)
        .ignoresSafeArea()
        .sheet(item: $statusDetail) { detail in
            statusDetails(detail)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showingMerchant, onDismiss: {
            if let kind = merchantPlacement {
                merchantPlacement = nil
                selectedKind = kind
                activeTool = .furniture
                showingBag = false
                store.feedback = "点选花园空位摆放\(kind.title)"
            }
        }) {
            V6MerchantView { merchantPlacement = $0 }
        }
    }

    private var gardenCanvas: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack(alignment: .topLeading) {
                V6GardenBackdrop(showsCompanion: false)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .accessibilityHidden(true)

                gardenScene(size: size)
                    .offset(y: gardenSceneOffset(in: size))

                V6InteractiveCompanion(size: size, guidance: companionGuidance,
                                       conversationAllowed: companionConversationAllowed,
                                       dismissRequest: companionDismissRequest)
                    .id(store.gardenIdentity)

                Button {
                    if !store.environmentLetters.isEmpty && store.letters.isEmpty { showingEnvironmentInbox = true }
                    else { onLetter() }
                } label: {
                    Color.clear.frame(width: 54, height: 54)
                        .overlay(alignment: .topTrailing) {
                            if store.hasUnreadLetters {
                            Image(store.isDemoTwo ? "V6DemoTwoEnvelope" : "V6ProfileFriendEnvelope").resizable().scaledToFit()
                                .frame(width: 27, height: 22).offset(x: 8, y: -8)
                                .overlay(alignment: .topTrailing) {
                                    if store.hasUnreadLetters { Circle().fill(coral).frame(width: 7, height: 7) }
                                }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(V6PressFeedbackStyle())
                .position(x: size.width * 0.32, y: size.height * 0.245)
                .accessibilityLabel(store.hasUnreadLetters ? "花园信箱，有新来信" : "花园信箱")

                TimelineView(.periodic(from: .now, by: 30)) { _ in
                if (store.merchantIsPresent || store.pendingMerchantRedemption != nil) && activeTool == .inspect && !showingBag && !editingFence {
                    Button { showingMerchant = true } label: {
                        VStack(spacing: 2) {
                            Image("GardenMerchantCart").resizable().scaledToFit().frame(width: 115, height: 83)
                            Text(store.merchantVisit?.index == 0 ? "行商初次到访" : "刺猬行商来啦")
                                .font(.caption2.bold()).padding(.horizontal, 9).padding(.vertical, 5)
                                .background(cream, in: Capsule())
                        }.foregroundStyle(ink)
                    }.buttonStyle(V6PressFeedbackStyle())
                        .accessibilityLabel("刺猬行商来访，打开种实兑换")
                        .accessibilityIdentifier("garden-merchant")
                        .position(x: size.width * 0.82, y: size.height * 0.37)
                }
                }

                VStack(spacing: 0) {
                    topBar
                        .padding(.horizontal, 14)
                        .padding(.top, max(55, size.height * 0.068))
                    Spacer(minLength: 0)
                    if showingBag {
                        inventoryPanel
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("v6-bag-drag")) } action: {
                                bagPanelFrame = $0
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, max(22, size.height * 0.035))
                    } else if editingFence {
                        fencePanel
                            .padding(.horizontal, 14)
                            .padding(.bottom, max(22, size.height * 0.035))
                    } else if activeTool == .paving {
                        pavingPanel
                            .padding(.horizontal, 14)
                            .padding(.bottom, max(22, size.height * 0.035))
                    } else {

                        if let feedback = store.feedback ?? (firstWaterTarget == nil ? nil : "第 2 步 · 点一下亮圈里的银杏"), careFeedback == nil {
                            Text(feedback)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ink)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(cream, in: Capsule())
                                .accessibilityAddTraits(.updatesFrequently)
                                .padding(.bottom, 10)
                                .allowsHitTesting(false)
                        }
                        dock
                    }
                }

                if showingEnvironmentHint {
                    environmentPanel
                        .position(x: size.width / 2, y: size.height * 630 / 852)
                        .zIndex(5)
                }

                if toolsOpen {
                    toolbar
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: .topTrailing)
                        .padding(.top, max(112, size.height * 0.13))
                        .padding(.trailing, 14)
                        .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                        .zIndex(3)
                }

                if showsDigHint && activeTool == .dig {
                    companionSpeech("银杏需要 3×3 耕地 · 连续开垦 9 格，每格 2 积分", size: size) {
                        showsDigHint = false
                    }
                        .transition(.opacity)
                        .zIndex(5)
                } else if let companionCareMessage {
                    companionSpeech(companionCareMessage, size: size) {
                        self.companionCareMessage = nil
                    }.transition(.opacity).zIndex(5)
                } else if let plant = focusedPlant, plant.id != store.current.environmentEvent?.plantID,
                          !showingBag, !editingFence {
                    companionBubble(size: size) {
                        V6PlantCareCard(plant: plant, result: careFeedback,
                                        onWater: { performCare(plant, fertilize: false) },
                                        onHarvest: { perform(sound:.harvest) { try store.harvest(plant.id) } },
                                        onDismiss: { selectedPlantID = nil; careFeedback = nil })
                    }
                    .transition(.opacity).zIndex(5)
                }

                if let bagDrag {
                    bagDragPreview(bagDrag, size: size)
                        .allowsHitTesting(false).zIndex(10_001)
                }

                if !showingBag && !editingFence && selectedKind == nil {
                    Button {
                        activeTool = .seeds
                        showingBag = true
                        toolsOpen = false
                    } label: {
                        VStack(spacing: 0) {
                            Image("V6HomeBag")
                                .resizable().scaledToFit()
                                .frame(width: 25, height: 25)
                                .frame(width: 52, height: 52)
                                .background(cream, in: Circle())
                                .overlay { Circle().stroke(ink, lineWidth: 1) }
                            Text("背包").font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(ink)
                    }
                    .buttonStyle(V6FullAreaButtonStyle())
                    .accessibilityLabel("打开背包")
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: .bottomTrailing)
                    .padding(.trailing, 21)
                    .padding(.bottom, max(148, size.height * 0.17))
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(name: "v6-bag-drag")
            .onAppear { sceneSize = size }
            .onChange(of: size) { _, size in sceneSize = size; bagDrag = nil }
            .background(cream)
            .clipped()
            .accessibilityHidden(showingShop || showsBirdUnlock || placedFurnitureHint != nil || !furnitureUnlocks.isEmpty || shouldGuideBirdStation || showsFirstDigGuide || showingEnvironmentInbox || visibleFirstGardenGuideStep != nil || guidedTool != nil)
            .allowsHitTesting(!showsFirstDigGuide && !showingEnvironmentInbox && visibleFirstGardenGuideStep == nil && guidedTool == nil)
            .overlay { gardenOverlays }
        }
    }

    private var gardenWithGuides: some View {
        gardenCanvas
        .ignoresSafeArea()
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showsCompetitionTools) {
            V6CompetitionToolsView().presentationDetents([.medium, .large])
        }
        .onAppear {
            store.prepareFirstGardenGuide()
            checkBirdUnlock()
            showFirstDigGuideIfNeeded()
            dismissedFirstGardenGuideStep = nil
        }
        .onDisappear { store.pauseEnvironmentInspection() }
        .onChange(of: showingEnvironmentHint) { _, showing in if !showing { store.pauseEnvironmentInspection() } }
        .onChange(of: store.environmentInspectionRequestID) { _, request in
            if request != nil {
                showingEnvironmentHint = true; activeTool = .inspect; toolsOpen = true
                selectedPlantID = nil; careFeedback = nil
            }
        }
        .onChange(of: store.current.level) { _, _ in checkBirdUnlock() }
        .onChange(of: store.pendingRewards.map(\.id)) { _, _ in checkBirdUnlock() }
        .onChange(of: store.current.didCompleteFirstGardenGuide) { _, _ in checkBirdUnlock() }
        .onChange(of: showingShop) { _, showing in if !showing { checkBirdUnlock() } }
        .animation(V6Motion.controls(reduceMotion: reduceMotion), value: showsBirdUnlock)
        .animation(V6Motion.controls(reduceMotion: reduceMotion), value: furnitureUnlocks)
        .onChange(of: store.current.didCompleteGinkgoExample) { _, _ in showFirstDigGuideIfNeeded() }
        .onChange(of: store.firstGardenGuideStep) { _, _ in
            guidedTool = nil
            dismissedFirstGardenGuideStep = nil
            store.prepareFirstGardenGuide()
        }
        .onChange(of: store.current.dugCells) { _, _ in
            if showsDigHint { advanceFirstDigGuideIfReady() }
        }
        .onChange(of: activeMoveID) { previous, current in
            guard let previous, current == nil else { return }
            Task { @MainActor in
                // Allow a normal onEnded to commit before cleaning up a cancelled gesture.
                guard activeMoveID == nil, dragging?.object.id == previous else { return }
                cancelDrag()
            }
        }
    }

    private var gardenContent: some View {
        gardenWithGuides
        .task(id: store.feedback) {
            guard let feedback = store.feedback else { return }
            do {
                try await Task.sleep(for: .seconds(3))
                guard store.feedback == feedback else { return }
                withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
                    store.feedback = nil
                }
            } catch { }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    store.onCloudWrite?()
                    try store.refreshGrowth()
                    store.refreshDemoTwoRecovery()
                    try store.refreshObservationInvitations()
                    try await Task.sleep(for: .seconds(store.isDemoTwo ? 0.25 : 60))
                }
                catch is CancellationError { return }
                catch { store.feedback = error.localizedDescription; return }
            }
        }
        .task(id: careFeedback?.id) {
            guard careFeedback != nil else { return }
            do {
                try await Task.sleep(for: .seconds(5))
                careFeedback = nil
            } catch { }
        }
        .task(id: companionCareFeedbackID) {
            guard companionCareMessage != nil else { return }
            do {
                try await Task.sleep(for: .seconds(5))
                withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) { companionCareMessage = nil }
            } catch { }
        }
        .confirmationDialog(selectedObject?.kind.title ?? "花园物品",
                            isPresented: Binding(get: { selectedObject != nil },
                                                 set: { if !$0 { selectedObject = nil } }),
                            titleVisibility: .visible) {
            if let object = selectedObject {
                if store.canHarvest(object.id) {
                    Button("收获种实") { perform(sound:.harvest) { try store.harvest(object.id) } }
                }
                Button("移动") {
                    activeTool = .move
                    movingID = object.id
                    toolsOpen = true
                    selectedObject = nil
                }
                if !object.kind.isPlant {
                    Button("翻转方向") { perform { try store.rotate(object.id) } }
                }
                Button("收回背包") { perform { try store.retrieve(object.id) } }
            }
        } message: {
            if let object = selectedObject {
                Text("占地 \(object.footprint.columns)×\(object.footprint.rows) 格")
            }
        }
        .sensoryFeedback(.selection, trigger: liftedID) { _, newID in newID != nil }
        .sensoryFeedback(.success, trigger: moveSuccess)
        .sensoryFeedback(.error, trigger: moveFailure)
        .onPreferenceChange(BagImageFrames.self) { bagFrames = $0 }
        .onChange(of: showingBag) { _, open in
            if !open, bagDrag?.settling == false { bagDrag = nil }
        }
        .onChange(of: activeTool) { _, newTool in
            digStroke = V6DigStroke()
            if newTool != .move { cancelDrag() }
            selectedPlantID = nil
            careFeedback = nil
        }
        .onChange(of: digGestureActive) { _, active in
            if !active { digStroke = V6DigStroke() }
        }

    }

    private var topBar: some View {
        HStack(alignment: .top, spacing: 9) {
            Button(action: onProfile) {
                VStack(spacing: 3) {
                    V6AvatarView()
                        .frame(width: 53, height: 53)
                        .background(cream, in: Circle())
                        .overlay { Circle().stroke(ink, lineWidth: 1.4) }
                    Text("Lv.\(store.current.level)")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(cream, in: Capsule())
                }
            }
            .buttonStyle(V6FullAreaButtonStyle())
            .accessibilityLabel("打开我的页面")
            .accessibilityValue("等级 \(store.current.level)，经验值 \(store.current.totalExperience)")

            TimelineView(.periodic(from: .now, by: 60)) { context in
                let season = V6GardenSeason.at(store.gardenDate(at: context.date))
                HStack(spacing: 0) {
                    Button { statusDetail = .season } label: {
                        statusCell(season?.rawValue ?? "—") {
                            Image(systemName: season?.symbol ?? "calendar").font(.system(size: 16, weight: .semibold))
                        }
                    }.accessibilityLabel("季节详情，\(season?.rawValue ?? "暂无数据")")
                        .accessibilityIdentifier("garden-status-season")
                    Button { statusDetail = .growth } label: {
                        statusCell(growthStatus) { Image("V6HomeLeaf").resizable().scaledToFit() }
                    }.accessibilityLabel("花园状态详情，\(growthStatus)")
                        .accessibilityIdentifier("garden-status-growth")
                    Button { statusDetail = .points } label: {
                        statusCell(store.pointsDescription) { Image("V6HomePoints").resizable().scaledToFit() }
                    }.accessibilityLabel("积分详情，\(store.pointsDescription)")
                        .accessibilityIdentifier("garden-status-points")
                }
                .overlay {
                    GeometryReader { geometry in
                        ForEach(1...2, id: \.self) { index in
                            divider.position(x: geometry.size.width * CGFloat(index) / 3,
                                             y: geometry.size.height / 2)
                        }
                    }.allowsHitTesting(false)
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(cream, in: Capsule())
                .overlay { Capsule().stroke(ink, lineWidth: 1.2) }
                .padding(.top, 4)
                .buttonStyle(V6FullAreaButtonStyle())
            }

            Button {
                withAnimation(reduceMotion ? .easeOut(duration: 0.12)
                              : .spring(response: 0.25, dampingFraction: 1)) {
                    toolsOpen.toggle()
                }
            } label: {
                Image("V6HomeWrench")
                    .resizable().scaledToFit()
                    .frame(width: 29, height: 29)
                    .frame(width: 47, height: 47)
                    .background(toolsOpen ? coral : cream, in: RoundedRectangle(cornerRadius: 16))
                    .overlay { RoundedRectangle(cornerRadius: 16).stroke(ink, lineWidth: 1.3) }
            }
            .buttonStyle(V6FullAreaButtonStyle())
            .accessibilityLabel(toolsOpen ? "收起工具栏" : "展开工具栏")
        }
        .foregroundStyle(ink)
    }

    /// Center the complete icon-and-label group within each separated third.
    private func statusCell<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: 5) {
            icon().frame(width: 16, height: 18).accessibilityHidden(true)
            Text(title).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 8)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .center)
        .frame(height: 44)
            .contentShape(Rectangle())
    }

    private var divider: some View {
        Rectangle().fill(Color(red: 0.63, green: 0.80, blue: 0.78))
            .frame(width: 1, height: 20)
    }

    private var growthStatus: String {
        let plants = store.current.objects.filter { $0.kind.isPlant }
        if plants.isEmpty { return "待探索" }
        if plants.allSatisfy({ $0.growth >= 100 }) { return "已长成" }
        if plants.contains(where: { store.careState(for: $0) == .paused }) { return "暂停中" }
        return "生长中"
    }

    private func statusDetails(_ detail: GardenStatusDetail) -> some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch detail {
                    case .season:
                        let date = store.gardenNow
                        Label(V6GardenSeason.at(date)?.rawValue ?? "季节暂无数据", systemImage: V6GardenSeason.at(date)?.symbol ?? "calendar")
                            .font(.largeTitle.bold())
                        Text(date.formatted(.dateTime.year().month().day())).font(.headline)
                        Text("季节按立春、立夏、立秋、立冬切换。回访时以植物的现场变化为准。")
                        if store.isCompetition { Text("季节随花园模拟时间变化。") }
                    case .growth:
                        Text(growthStatus).font(.largeTitle.bold())
                        let plants = store.current.objects.filter { $0.kind.isPlant }
                        LabeledContent("花园植物", value: "\(plants.count) 株")
                        LabeledContent("已经长成", value: "\(plants.filter { $0.growth >= 100 }.count) 株")
                        LabeledContent("暂停生长", value: "\(plants.filter { store.careState(for: $0) == .paused }.count) 株")
                        Text("这里展示花园里的生长状态。真实植物的状态请到现场观察，并记录在对应档案里。")
                    case .points:
                        Label(store.pointsDescription, systemImage: "star.fill").font(.largeTitle.bold())
                        Text("探索、回访和花园任务可以获得积分，用于开垦和兑换种子、家具。")
                        if store.mode == .formal {
                            Text("修改会先保存本机，联网后自动同步；积分和库存以云端结算为准。")
                        }
                    }
                }
                .foregroundStyle(ink).padding(24).frame(maxWidth: 500, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .background(cream.ignoresSafeArea())
            .navigationTitle(detail.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { statusDetail = nil } } }
        }
        .tint(ink)
    }

    private var focusedPlant: V6GardenObject? {
        let id = careFeedback?.plantID ?? selectedPlantID
        return store.current.objects.first { $0.id == id }
    }

    private var firstWaterTarget: V6GardenObject? {
        guard activeTool == .water, store.firstGardenGuideStep == .water else { return nil }
        return store.current.objects.first { $0.kind == .ginkgo && $0.lastCareAt == nil }
            ?? store.current.objects.first { $0.kind == .ginkgo }
    }

    private func performCare(_ object: V6GardenObject, fertilize: Bool) {
        let now = Date()
        carePlaybacks.removeAll { $0.endsAt <= now }
        guard !carePlaybacks.contains(where: { $0.plantID == object.id }) else { return }
        do {
            let presentsReward = store.shouldPresentCareReward(fertilize: fertilize)
            let previousPoints = store.current.points
            let previousExperience = store.current.totalExperience
            let result = try store.care(for: object.id, fertilize: fertilize)
            // Start the full visual timeline after the synchronous save completes.
            // The gate is installed in this same main-actor turn as the reward.
            let playback = V6CarePlayback(plantID: object.id, kind: fertilize ? .fertilizer : .water,
                                          startedAt: Date(), reduceMotion: reduceMotion, artworkObject: object)
            store.activeCareAnimationIDs.insert(playback.id)
            V6SoundEffects.shared.play(fertilize ? .plant : .water)
            selectedPlantID = nil
            careFeedback = result
            carePlaybacks.append(playback)
            store.feedback = nil
            if !presentsReward {
                let points = store.current.points - previousPoints
                let experience = store.current.totalExperience - previousExperience
                var message = "给\(object.kind.title)\(fertilize ? "施肥" : "浇水")了"
                if points > 0 { message += "，积分 +\(points)" }
                if experience > 0 { message += " · 经验 +\(experience)" }
                if points == 0 && experience == 0 { message += "，今天的照料积分已领满" }
                companionCareMessage = message
                companionCareFeedbackID = UUID()
            } else { companionCareMessage = nil }
            moveSuccess += 1

        } catch {
            V6SoundEffects.shared.play(.notice)
            careFeedback = nil
            selectedPlantID = object.kind.isPlant ? object.id : nil
            store.feedback = error.localizedDescription
            moveFailure += 1
        }
    }

    @ViewBuilder private var gardenOverlays: some View {
        if showsGardenWrapUp {
            V6GardenWrapUpView(hasRealPlant: !store.ownedTwinArchives.isEmpty,
                onContinue: {
                    activeTool = .inspect; showingBag = false; toolsOpen = false
                    selectedKind = nil; movingID = nil; furnitureGuide = nil
                    store.feedback = nil
                    withAnimation(V6Motion.guidance(reduceMotion: reduceMotion)) {
                        showsGardenWrapUp = false
                        showsFreeExplorationGuide = true
                    }
                }, onGarden: {
                    guard store.acknowledgeGardenWrapUp() else { return }
                    showsGardenWrapUp = false
                    checkBirdUnlock()
                })
                .transition(.opacity).zIndex(15)
        }
        if let step = revealedFirstGardenGuideStep {
            V6FirstGardenGuideView(step: step, onAction: {
                dismissFirstGardenGuide(step)
                followFirstGardenGuide(step)
            }, onLater: { dismissFirstGardenGuide(step) })
            .transition(.opacity)
            .zIndex(8)
        }
        if showingEnvironmentInbox {
            V6EnvironmentInboxView(onClose: {
                showingEnvironmentInbox = false
                environmentLetterToOpen = nil
            }, onInspect: {
                showingEnvironmentInbox = false
                environmentLetterToOpen = nil
                inspectEnvironmentPlant()
            }, initialLetterID: environmentLetterToOpen)
            .transition(.opacity).zIndex(13)
        }
        if showsFirstDigGuide {
            firstDigGuide
                .transition(.opacity)
                .zIndex(9)
        }
        if showingShop {
            V6BirdShopView(onClose: { setShopVisible(false) }, onPlaceFurniture: { kind in
                setShopVisible(false)
                activeTool = .furniture
                selectedKind = kind
                showingBag = true
                toolsOpen = false
                store.feedback = "\(kind.title)已选好，轻点花园空地摆放"
            }, opensFurniture: shopOpensFurniture, focusedKind: shopFocusedKind, onExplore: {
                setShopVisible(false)
                onExplore()
            })
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
        }
        if !furnitureUnlocks.isEmpty {
            V6FurnitureUnlockCard(kinds: furnitureUnlocks, onContinue: {
                let next = furnitureUnlocks.first
                guard store.acknowledgeFurnitureUnlocks(furnitureUnlocks) else { return }
                furnitureUnlocks = []
                if let next { beginFurnitureExperience(next) }
            }, onLater: {
                guard store.acknowledgeFurnitureUnlocks(furnitureUnlocks) else { return }
                furnitureUnlocks = []
            }, onChoose: { kind in
                guard store.acknowledgeFurnitureUnlocks(furnitureUnlocks) else { return }
                furnitureUnlocks = []
                beginFurnitureExperience(kind)
            })
            .transition(.opacity).zIndex(11)
        }
        if showsBirdUnlock {
            ZStack {
                cream.opacity(0.5).ignoresSafeArea()
                V6BirdUnlockCard(badge: "LV.\(V6ProgressionPolicy.birdShopUnlockLevel) 解锁", onPlace: {
                    guard store.acknowledgeBirdUnlock() else { return }
                    showsBirdUnlock = false
                    selectedKind = .birdStation
                    activeTool = .furniture
                    showingBag = false
                    toolsOpen = false
                    store.feedback = "鸟架占 2×2 格，点选空位摆放"
                }, onLater: {
                    guard store.acknowledgeBirdUnlock() else { return }
                    showsBirdUnlock = false
                    careFeedback = nil
                    selectedPlantID = nil
                    companionCareMessage = nil
                    store.feedback = "鸟架已放进背包，去「背包 → 家具」随时摆放。"
                }).padding(.horizontal, 29)
            }.transition(.opacity).zIndex(11)
        }
        if let kind = placedFurnitureHint, store.pendingRewards.isEmpty {
            V6FurnitureUnlockCard(kinds: [kind],
                title: kind == .birdStation ? "小鸟来做客了" : "\(kind.title)已经摆好了",
                detail: V6FurnitureExperiencePolicy.detail(kind),
                actionTitle: kind == .birdStation ? "下一步：试着点小鸟" : kind == .observationDesk ? "下一步：打开观察手账" : "试着点亮叶灯",
                onContinue: { continueAfterFurniturePlacement(kind) },
                onLater: {
                    placedFurnitureHint = nil
                    if kind == .birdStation { awaitingBirdShopTap = false; postponedShopGuide = true }
                })
            .transition(.opacity).zIndex(14)
        }
    }

    private func checkBirdUnlock() {
        guard !store.needsGardenWrapUp, !showingShop, store.pendingRewards.isEmpty, store.firstGardenGuideStep == nil,
              !showsFirstDigGuide, !showingEnvironmentInbox else { return }
        store.prepareBirdShopUnlock()
        if !store.isDemo && store.isBirdShopUnlocked, store.current.didAcknowledgeBirdUnlock != true,
           !store.current.objects.contains(where: { $0.kind == .birdStation }),
           store.current.inventory[.birdStation, default: 0] > 0 {
            showsBirdUnlock = true
        } else if !store.needsBirdShopGuide, store.isBirdShopUnlocked,
                  !store.unseenFurnitureUnlocks.isEmpty {
            furnitureUnlocks = store.unseenFurnitureUnlocks
        }
    }

    private var shouldGuideBirdStation: Bool {
        !store.needsGardenWrapUp && isVisible && mounted && (store.needsBirdShopGuide || awaitingBirdShopTap) && !postponedShopGuide && placedFurnitureHint == nil && store.firstGardenGuideStep == nil && store.pendingRewards.isEmpty &&
        !showingShop && !showsBirdUnlock && furnitureUnlocks.isEmpty && !showingBag && !toolsOpen &&
        !showsFirstDigGuide && !showingEnvironmentInbox &&
        guidedTool == nil && selectedKind == nil &&
        store.current.objects.contains(where: { $0.kind == .birdStation })
    }

    private func birdShopInvitation(frame: CGRect, viewport: CGSize) -> some View {
        let card = V6GuideCardLayout(target: frame, viewport: viewport, width: min(300, viewport.width - 40), height: 154)
        return VStack(spacing: 10) {
            HStack {
                Text("小鸟商店开门啦").font(.title3.bold())
                Spacer()
                Button { activeBirdID = nil } label: { Image(systemName: "xmark").frame(width: 36, height: 36) }
                    .accessibilityLabel("收起小鸟的邀请")
            }
            Text("啾，来挑选种子和家具吧！").font(.subheadline)
            Button("进入小鸟商店") { activeBirdID = nil; useFurniture(.birdStation) }
                .font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 48)
                .background(ink, in: Capsule())
        }
        .foregroundStyle(ink).padding(16).frame(width: card.width)
        .background(cream, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(V6ProfileStyle.yellow, lineWidth: 2) }
        .shadow(color: .black.opacity(0.2), radius: 14, y: 6)
        .position(card.center)
        .transition(.opacity)
    }

    private func birdStationGuide(frame: CGRect, viewport: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.52).mask {
                Path { path in
                    path.addRect(CGRect(origin: .zero, size: viewport))
                    path.addRoundedRect(in: frame.insetBy(dx: -6, dy: -6), cornerSize: .init(width: 20, height: 20))
                }.fill(style: FillStyle(eoFill: true))
            }
            .contentShape(Rectangle()).onTapGesture { }
            .accessibilityHidden(true)
            Button {
                V6SoundEffects.shared.play(.bird)
                useFurniture(.birdStation)
            } label: {
                RoundedRectangle(cornerRadius: 20).stroke(V6ProfileStyle.yellow, lineWidth: 3)
                    .frame(width: max(44, frame.width + 12), height: max(44, frame.height + 12))
                    .contentShape(Rectangle())
            }
            .position(x: frame.midX, y: frame.midY)
            .buttonStyle(V6FullAreaButtonStyle())
            .accessibilityLabel("进入小鸟商店")
            .accessibilityIdentifier("tutorial-open-bird-shop")
            let card = V6GuideCardLayout(target: frame, viewport: viewport,
                                         width: min(290, viewport.width - 48), height: 150)
            VStack(spacing: 8) {
                if card.isBelowTarget { card.arrow }
                Text("轻点小鸟，进入商店").font(.headline)
                Text("种子和家具都可以在这里兑换。").font(.subheadline)
                Button("稍后再看") { awaitingBirdShopTap = false; postponedShopGuide = true }
                    .frame(minHeight: 44).buttonStyle(V6PressFeedbackStyle())
                if !card.isBelowTarget { card.arrow }
            }
            .foregroundStyle(ink).padding(16).frame(width: card.width)
            .background(cream, in: RoundedRectangle(cornerRadius: 22))
            .position(card.center)
        }
        .accessibilityAddTraits(.isModal)
    }

    private func beginFurnitureExperience(_ kind: V6GardenObjectKind) {
        if store.current.objects.contains(where: { $0.kind == kind }) { useFurniture(kind); return }
        if store.current.inventory[kind, default: 0] > 0 {
            activeTool = .furniture
            selectedKind = kind
            showingBag = true
            toolsOpen = false
            store.feedback = "\(kind.title)已选好，轻点空地摆放；使用移动工具可以调整位置"
        } else {
            shopOpensFurniture = true
            shopFocusedKind = kind
            setShopVisible(true)
        }
    }

    private func continueAfterFurniturePlacement(_ kind: V6GardenObjectKind) {
        placedFurnitureHint = nil
        if kind == .birdStation {
            // The next step only points out the bird; the child opens the shop.
            awaitingBirdShopTap = true
            postponedShopGuide = false
            activeBirdID = nil
            showingBag = false
            toolsOpen = false
            selectedKind = nil
            movingID = nil
            activeTool = .inspect
            store.feedback = nil
        } else {
            useFurniture(kind)
        }
    }

    private func useFurniture(_ kind: V6GardenObjectKind) {
        if kind == .birdStation {
            awaitingBirdShopTap = false
            shopFocusedKind = nil
            shopOpensFurniture = false
            setShopVisible(true)
        } else if kind == .observationDesk {
            let latest = store.latestRealGardenObservation
            onJournal(latest?.archiveID, latest?.photo.id)
        } else if kind == .lamp {
            if let object = store.current.objects.first(where: { $0.kind == kind }) { toggleLamp(object.id) }
        } else {
            store.feedback = "\(kind.title)就在花园里，轻点查看，或使用移动工具调整位置"
        }
    }

    private func finishFurniturePlacement(_ kind: V6GardenObjectKind) {
        guard kind == .birdStation || kind == .observationDesk || kind == .lamp else { return }
        placedFurnitureHint = kind
        showingBag = false
        selectedKind = nil
        activeTool = .inspect
    }

    private func toggleLamp(_ id: UUID) {
        withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
            if !litLampIDs.insert(id).inserted { litLampIDs.remove(id) }
        }
    }

    private func showFirstDigGuideIfNeeded() {
        guard store.isDemo, store.needsFirstDigGuide else { return }
        withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
            showsFirstDigGuide = true
        }
    }

    private func advanceFirstDigGuideIfReady() {
        guard store.hasPlantableGinkgoPlot else { return }
        withAnimation(V6Motion.drawer(reduceMotion: reduceMotion)) {
            showsDigHint = false
            activeTool = .seeds
            toolsOpen = false
            showingBag = true
        }
        store.feedback = "耕地准备好了，从背包选择银杏种子，放到这片 3×3 耕地上"
    }

    private func inspectEnvironmentPlant() {
        store.inspectEnvironmentPlant()
        showingEnvironmentHint = true
        selectedPlantID = nil
        careFeedback = nil
        activeTool = .inspect
        toolsOpen = true
    }

    @ViewBuilder private var environmentPanel: some View {
        if let event = store.current.environmentEvent {
            let text: String = {
                if event.recoveredAt != nil { return "植物又精神起来啦！\n来信也收好了，继续探索吧。" }
                if event.didCollectReward {
                    let plant = store.current.objects.first { $0.id == event.plantID }
                    if let plant, store.isEnvironmentSuitable(plant) {
                        return "它正在恢复。\n给它一点时间，之后再看看。"
                    }
                    return "植物还需要合适的环境。\n再看看来信里的线索。"
                }
                if event.adjustedAt != nil { return "新位置合适！\n植物会慢慢恢复。" }
                if let dragging, dragging.object.id == event.plantID {
                    let anchor = V6GardenProjection.moveAnchor(for: dragging.object,
                                                               translation: dragging.translation,
                                                               in: sceneSize ?? V6DemoTwoGardenPolicy.referenceSize)
                    if !store.isDemoTwo { return "试着换到环境合适的位置，\n放好后再看看植物的反馈。" }
                    if store.canPlace(.sunflower, at: anchor, moving: event.plantID),
                       V6DemoTwoGardenPolicy.isSuitable(anchor) {
                        return "这里排水更好。\n绿色格子表示可以放下。"
                    }
                    return "拿起来啦！\n拖到离河岸远一点的空地。"
                }
                return store.activeEnvironmentDefinition?.knowledge ?? "看看植物与环境线索，调整后再观察。"
            }()
            V6EnvironmentTaskPanel(text: text,
                actionTitle: event.adjustedAt == nil && activeTool != .move ? "选择移栽工具 →" : nil,
                action: {
                    activeTool = .move
                    movingID = event.plantID
                    toolsOpen = true
                    selectedKind = nil
                    showingBag = false
                }, onDismiss: { showingEnvironmentHint = false })
        }
    }

    private func riverScene(size: CGSize) -> some View {
        let scale = V6GardenProjection.scale(in: size)
        let rect = V6DemoTwoGardenPolicy.riverRect
        return Image("V6DemoTwoRiver").resizable().scaledToFit()
            .frame(width: rect.width * scale, height: rect.height * scale)
            .position(x: (size.width - 393 * scale) / 2 + rect.midX * scale,
                      y: (size.height - 852 * scale) / 2 + rect.midY * scale)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func gardenSceneOffset(in size: CGSize) -> CGFloat {
        store.mode == .demo ? V6GardenProjection.demoSceneOffset(in: size) : 0
    }

    private func companionBubble<Content: View>(size: CGSize,
                                               @ViewBuilder content: () -> Content) -> some View {
        let scale = V6GardenProjection.scale(in: size)
        // Follow the independently rendered doorway, not the movable grid.
        let top = V6CompanionProjection.bubbleTop(in: size)
        // An open toolbar stays reachable: the bubble moves into the space left of it.
        let reservedTrailing: CGFloat = toolsOpen ? Self.toolbarReservedWidth : 0
        let availableWidth = size.width - reservedTrailing
        let bubbleWidth = max(0, min(availableWidth - (toolsOpen ? 24 : 48), 340 * scale))
        let bubbleLeading = max(12, (availableWidth - bubbleWidth) / 2)
        let pointerOffset = min(max(size.width / 2 - (bubbleLeading + bubbleWidth / 2),
                                    -bubbleWidth / 2 + 24), bubbleWidth / 2 - 24)
        return VStack(spacing: 0) {
            Path { path in
                path.move(to: CGPoint(x: 9, y: 0))
                path.addLine(to: CGPoint(x: 18, y: 10))
                path.addLine(to: CGPoint(x: 0, y: 10))
                path.closeSubpath()
            }
            .fill(cream).frame(width: 18, height: 10)
            .offset(x: pointerOffset)
            .accessibilityHidden(true)
            content()
        }
        .frame(width: bubbleWidth)
        .padding(.leading, bubbleLeading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, max(0, top))
        .animation(V6Motion.controls(reduceMotion: reduceMotion), value: toolsOpen)
    }

    private var companionConversationAllowed: Bool {
        !store.needsGardenWrapUp && scenePhase == .active && visibleFirstGardenGuideStep == nil && guidedTool == nil &&
        !showingShop && !showsBirdUnlock && !shouldGuideBirdStation && !showsFirstDigGuide &&
        !showingEnvironmentInbox && !showingEnvironmentHint &&
        !showingBag && !editingFence && selectedKind == nil && focusedPlant == nil &&
        companionCareMessage == nil && !(showsDigHint && activeTool == .dig) &&
        furnitureUnlocks.isEmpty && placedFurnitureHint == nil &&
        store.pendingRewards.isEmpty && statusDetail == nil && !showsCompetitionTools
    }

    private var companionGuidance: String {
        if let step = store.firstGardenGuideStep {
            switch step {
            case .explore: return "点下方拍照探索，认识身边的一株植物吧。"
            case .dig: return "点右上角扳手，选择开垦，准备连续的 3×3 耕地吧。"
            case .plant: return "打开背包，点选银杏种子再点 3×3 耕地，也可以向上把种子拖进耕地。"
            case .water: return "先点右上角扳手里的「浇水」工具，再点花园里刚种下的银杏。"
            case .decorate: return "背包里有送你的花园圆凳，找块空地摆好它吧。"
            case .moveFurniture: return "选择移动工具，试着把圆凳搬到另一块空地。"
            }
        }
        if store.hasUnreadLetters { return "信箱里有新来信，看看植物朋友想告诉你什么吧。" }
        if store.current.objects.contains(where: { $0.kind.isPlant && $0.growth >= 100 }) {
            return "有植物长大啦，点它看看现在能做些什么。"
        }
        if store.current.inventory.contains(where: { $0.key.isPlant && $0.value > 0 }) {
            return "背包里还有种子，找一块合适的耕地种下它吧。"
        }
        if store.needsBirdShopGuide {
            return store.current.objects.contains(where: { $0.kind == .birdStation })
                ? "花园的小鸟商店准备好了，去鸟架旁看看吧。"
                : "背包里有新鸟架，把它摆进花园，给小鸟找个落脚处吧。"
        }
        if store.current.archives.isEmpty { return "点下方拍照探索，认识身边的一株植物吧。" }
        return "再去看看认识的植物，记录今天的新发现吧。"
    }

    private func companionSpeech(_ message: String, size: CGSize,
                                 actionTitle: String? = nil, action: (() -> Void)? = nil,
                                 onDismiss: @escaping () -> Void) -> some View {
        companionBubble(size: size) {
            HStack(spacing: 8) {
                VStack(spacing: 8) {
                    Text(message)
                        .font(.system(size: 15, weight: .semibold))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel("种子伙伴说：\(message)")
                    if let actionTitle, let action {
                        Button(action: action) {
                            Text(actionTitle)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(ink, in: RoundedRectangle(cornerRadius: 14))
                                .contentShape(Rectangle())
                        }
                            .buttonStyle(V6PressFeedbackStyle())
                    }
                }
                Button {
                    withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
                        onDismiss()
                    }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(V6PressFeedbackStyle())
                .accessibilityLabel("关闭种子伙伴的提示")
            }
            .foregroundStyle(ink)
            .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
            .background(cream, in: RoundedRectangle(cornerRadius: 24))
        }
    }

    private var canPresentGardenWrapUp: Bool {
        isVisible && mounted && !showsFreeExplorationGuide && store.needsGardenWrapUp && store.pendingRewards.isEmpty &&
            dragging == nil && liftedID == nil && bagDrag == nil &&
            carePlaybacks.isEmpty && digPlaybacks.isEmpty && store.activeCareAnimationIDs.isEmpty &&
            !showingShop && !showingEnvironmentInbox
    }

    private var visibleFirstGardenGuideStep: V6FirstGardenGuideStep? {
        guard isVisible, mounted, !showingShop, !showsBirdUnlock, placedFurnitureHint == nil, furnitureUnlocks.isEmpty, !showsFirstDigGuide, !showingEnvironmentInbox,
              store.pendingRewards.isEmpty, digPlaybacks.isEmpty, carePlaybacks.isEmpty,
              store.activeCareAnimationIDs.isEmpty,
              let step = store.firstGardenGuideStep, dismissedFirstGardenGuideStep != step else { return nil }
        return step
    }

    private var unreadLetterIDs: Set<UUID> { store.unreadArrivalLetterIDs }
    private var pendingArrivalIDs: Set<UUID> { unreadLetterIDs.subtracting(dismissedLetterIDs) }

    @ViewBuilder private var letterNotice: some View {
        if showsLetterNotice {
            if store.isCompetition {
                V6LetterArrivalCard(count: pendingArrivalIDs.count, onOpen: openArrival,
                                    onDismiss: dismissArrival)
                    .transition(.opacity)
            } else {
                V6LetterArrivalBanner(count: pendingArrivalIDs.count, onOpen: openArrival,
                                      onDismiss: dismissArrival)
                    .padding(.horizontal, 18).padding(.top, 112)
                    .transition(.opacity)
            }
        }
    }

    private func dismissArrival() { dismissedLetterIDs.formUnion(pendingArrivalIDs) }

    private func openArrival() {
        let pending = pendingArrivalIDs
        if let highlighted = store.current.highlightedLetterID, pending.contains(highlighted),
           store.environmentLetters.contains(where: { $0.id == highlighted }) {
            dismissedLetterIDs.insert(highlighted)
            environmentLetterToOpen = highlighted
            showingEnvironmentInbox = true
        } else if let letter = store.letters.first(where: { pending.contains($0.id) }) {
            dismissedLetterIDs.insert(letter.id)
            onOpenLetter(letter.id)
        } else if let letter = store.environmentLetters.first(where: { pending.contains($0.id) }) {
            dismissedLetterIDs.insert(letter.id)
            environmentLetterToOpen = letter.id
            showingEnvironmentInbox = true
        } else {
            dismissArrival()
            onLetter()
        }
    }

    private var showsLetterNotice: Bool {
        let guideBlocks = store.isCompetition ? visibleFirstGardenGuideStep != nil : store.firstGardenGuideStep != nil
        return isVisible && mounted && scenePhase == .active && !pendingArrivalIDs.isEmpty &&
        !store.needsGardenWrapUp && !guideBlocks && revealedFirstGardenGuideStep == nil &&
        store.pendingRewards.isEmpty && store.activeCareAnimationIDs.isEmpty &&
        !showsBirdUnlock && furnitureUnlocks.isEmpty && placedFurnitureHint == nil &&
        !showingShop && !showingMerchant && !showingBag && !showingEnvironmentInbox && !showsCompetitionTools &&
        statusDetail == nil && guidedTool == nil && furnitureGuide == nil &&
        !editingFence && (store.isCompetition || activeTool == .inspect) &&
        dragging == nil && bagDrag == nil && !digGestureActive && digPlaybacks.isEmpty && carePlaybacks.isEmpty
    }

    private func dismissFirstGardenGuide(_ step: V6FirstGardenGuideStep) {
        withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
            dismissedFirstGardenGuideStep = step
        }
    }

    private func followFirstGardenGuide(_ step: V6FirstGardenGuideStep) {
        switch step {
        case .explore: onExplore()
        case .dig, .plant, .water, .decorate, .moveFurniture:
            activeTool = step == .plant ? .seeds : step == .decorate ? .furniture : .inspect
            guidedTool = step == .dig ? .dig : step == .water ? .water : step == .moveFurniture ? .move : nil
            if step == .decorate { furnitureGuide = .bag }
            selectedKind = nil
            movingID = nil
            editingFence = false
            fenceDraft = nil
            showingMaterials = false
            showingBag = step == .plant || step == .decorate
            toolsOpen = !showingBag
            showsDigHint = false
            store.feedback = nil
        }
    }

    private var firstDigGuide: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
                .accessibilityHidden(true)
            VStack(spacing: 16) {
                Image("GardenToolDig")
                    .resizable().scaledToFit().frame(width: 56, height: 56)
                    .frame(width: 96, height: 96)
                    .background(mint, in: Circle())
                    .accessibilityHidden(true)
                Text("先开垦，再播种")
                    .font(.system(size: 23, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Text("银杏种子已放进背包。先选择开垦工具，点出一片连续的 3×3 耕地，共 9 格，每格花费 2 积分。准备好后，再从背包把银杏种子放到耕地上。")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    store.acknowledgeFirstDigGuide()
                    withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
                        showsFirstDigGuide = false
                        showsDigHint = true
                        activeTool = .inspect
                        guidedTool = .dig
                        selectedKind = nil
                        movingID = nil
                        showingBag = false
                        toolsOpen = true
                    }
                    advanceFirstDigGuideIfReady()
                } label: {
                    Text("选择开垦工具").font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(ink, in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(V6PressFeedbackStyle())
                Button(action: {
                    store.acknowledgeFirstDigGuide()
                    withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
                        showsFirstDigGuide = false
                    }
                }) {
                    Text("稍后再说")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ink)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            .foregroundStyle(ink)
            .padding(24)
            .frame(maxWidth: 330)
            .background(cream, in: RoundedRectangle(cornerRadius: 28))
            .padding(.horizontal, 24)
        }
        .accessibilityAddTraits(.isModal)
    }

    private func selectTool(_ tool: GardenTool) {
        withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) { guidedTool = nil }
        activeTool = tool
        if tool == .water, store.firstGardenGuideStep == .water {
            toolsOpen = false
            careFeedback = nil
        }
        if tool == .move, store.firstGardenGuideStep == .moveFurniture { furnitureGuide = .selectPlaced }
        movingID = nil; selectedKind = nil; editingFence = false; fenceDraft = nil
        showingBag = tool == .seeds || tool == .furniture
        if showingBag { showingMaterials = false }
        store.feedback = tool == .furniture && store.firstGardenGuideStep == .decorate
            ? "把背包里的圆凳向上拖到任意可用空地后松手" : nil
    }

    private func toolLabel(_ tool: GardenTool) -> some View {
        VStack(spacing: 1) {
            Image(tool.asset).resizable().scaledToFit().frame(width: 23, height: 23)
            Text(tool.title).font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(ink).frame(width: 56, height: 48)
        .background(activeTool == tool ? coral.opacity(0.45) : mint,
                    in: RoundedRectangle(cornerRadius: 24))
        .contentShape(Rectangle())
    }

    private func furnitureGuideFrame(_ stage: FurnitureGuideStage, anchors: [FurnitureGuideTarget: Anchor<CGRect>], geometry: GeometryProxy) -> CGRect? {
        switch stage {
        case .bag: return anchors[.bagItem].map { geometry[$0] }
        case .selectPlaced: return anchors[.placedStool].map { geometry[$0] }

        }
    }
    private func furnitureGuideTitle(_ stage: FurnitureGuideStage) -> String {
        switch stage { case .bag: "把圆凳拖进花园"; case .selectPlaced: "拖动圆凳，重新布置" }
    }
    private func furnitureGuideDetail(_ stage: FurnitureGuideStage) -> String {
        switch stage {
        case .bag: "把背包里的圆凳向上拖到你喜欢的空地后松手。绿色表示可以放下，红色时换个位置。"
        case .selectPlaced: "按住圆凳拖动，移到任意绿色空位后松手。花园由你自由布置，也可以点选后再点新位置。"
        }
    }

    private func toolSpotlight(_ tool: GardenTool, frame: CGRect, viewport: CGSize) -> some View {
        let cardWidth = max(120, min(240, frame.minX - 28))
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.58)
                .mask {
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: viewport))
                        path.addRoundedRect(in: frame.insetBy(dx: -5, dy: -5), cornerSize: .init(width: 27, height: 27))
                    }.fill(style: FillStyle(eoFill: true))
                }
                .contentShape(Rectangle()).onTapGesture { }
                .accessibilityHidden(true)
            Button { selectTool(tool) } label: {
                toolLabel(tool)
                    .overlay { RoundedRectangle(cornerRadius: 24).stroke(V6ProfileStyle.yellow, lineWidth: 3) }
            }
            .buttonStyle(V6FullAreaButtonStyle())
            .position(x: frame.midX, y: frame.midY)
            .accessibilityLabel("\(tool.title)工具")
            .accessibilityHint("轻点选择，再在花园里使用")
            .accessibilityIdentifier("tutorial-select-\(tool.rawValue)")
            let cardCenter = CGPoint(x: frame.minX - cardWidth / 2 - 14, y: frame.midY)
            HStack(spacing: 10) {
                Text(tool == .water ? "第 1 步 · 点一下浇水工具" : "点这里，选择\(tool.title)工具").font(.subheadline.bold())
                    .fixedSize(horizontal: false, vertical: true)
                V6GuideArrow(from: CGPoint(x: cardCenter.x + cardWidth / 2 - 28, y: cardCenter.y),
                             to: CGPoint(x: frame.midX, y: frame.midY))
            }
            .foregroundStyle(ink).padding(14).frame(width: cardWidth)
            .background(cream, in: RoundedRectangle(cornerRadius: 18))
            .position(cardCenter)
            Button("稍后再说") { withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) { guidedTool = nil } }
                .font(.subheadline.bold()).foregroundStyle(.white)
                .frame(minWidth: 88, minHeight: 44)
                .position(x: viewport.width / 2, y: viewport.height - 75)
        }
        .transition(.opacity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { guidedTool = nil }
    }

    /// Toolbar width (56pt buttons + 10pt capsule inset), its 14pt edge inset and an 8pt gap.
    private static let toolbarReservedWidth: CGFloat = 88

    private var toolbar: some View {
        VStack(spacing: 4) {
            ForEach(GardenTool.allCases) { tool in
                Button { selectTool(tool) } label: { toolLabel(tool) }
                .buttonStyle(V6FullAreaButtonStyle())
                .anchorPreference(key: GardenToolAnchorKey.self, value: .bounds) { [tool: $0] }
                .accessibilityLabel("\(tool.title)工具")
            }
            if store.isCompetition {
                Button {
                    toolsOpen = false
                    showsCompetitionTools = true
                } label: {
                    VStack(spacing: 1) {
                        Image(systemName: "forward.fill").font(.system(size: 20))
                            .frame(width: 23, height: 23)
                        Text("流光加速").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(ink).frame(width: 56, height: 48)
                    .background(mint, in: RoundedRectangle(cornerRadius: 24))
                }
                .buttonStyle(V6FullAreaButtonStyle())
                .accessibilityIdentifier("competition-tools")
                .accessibilityLabel("流光加速")
            }
        }
        .padding(5)
        .background(cream, in: Capsule())
        .overlay { Capsule().stroke(ink, lineWidth: 1) }
    }

    private func gardenGround(in size: CGSize) -> some View {
        ZStack {
            GardenGrid(hiddenSoil: Set(digPlaybacks.map(\.cell)), dug: store.current.dugCells.subtracting(
                store.current.objects.filter { $0.sceneArtwork != nil && !$0.isEnvironmentArtwork }.flatMap(\.occupiedCells)),
                       paved: store.current.pavedCells ?? [], showsGrid: showsGrid, size: size,
                       usesPageFivePaths: store.mode == .demo,
                       excludedCells: store.current.blockedWaterCells ?? [])
                .equatable()
                .allowsHitTesting(false)

            if !digPlaybacks.isEmpty {
                V6DigEffectsLayer(playbacks: digPlaybacks, dug: store.current.dugCells, size: size) { now in
                    digPlaybacks.removeAll { $0.endsAt <= now }
                }
            }

        }
        .allowsHitTesting(false)
    }

    private func gardenScene(size: CGSize) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60, paused: carePlaybacks.isEmpty)) { timeline in
            gardenSceneFrame(size: size, date: timeline.date)
        }
        .task(id: carePlaybacks.map(\.id)) {
            guard let deadline = carePlaybacks.map(\.endsAt).min() else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, deadline.timeIntervalSinceNow) + 0.001))
                try Task.checkCancellation()
                carePlaybacks.removeAll { $0.endsAt <= Date() }
            } catch { }
        }
    }

    private func gardenSceneFrame(size: CGSize, date: Date) -> some View {
        ZStack(alignment: .topLeading) {
            if store.isDemoTwo { riverScene(size: size) }
            gardenGround(in: size)
            V6CareEffectsFrame(playbacks: carePlaybacks, objects: store.current.objects,
                               size: size, date: date, plane: .underPlant)

            if let target = firstWaterTarget {
                let point = V6GardenProjection.point(for: target, in: size)
                let scale = V6GardenProjection.scale(in: size)
                Ellipse().fill(V6ProfileStyle.yellow.opacity(0.22))
                    .overlay { Ellipse().stroke(V6ProfileStyle.yellow, lineWidth: 2.5) }
                    .frame(width: 72 * scale, height: 38 * scale)
                    .position(point)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            if showingEnvironmentHint, activeTool == .inspect,
               let plant = store.current.objects.first(where: { $0.id == store.current.environmentEvent?.plantID }) {
                let ground = V6GardenProjection.point(for: plant, in: size)
                let scale = V6GardenProjection.scale(in: size)
                Ellipse().fill(Color.yellow.opacity(0.28))
                    .overlay { Ellipse().stroke(Color.yellow.opacity(0.8), lineWidth: 1.5) }
                    .frame(width: 101 * scale, height: 61 * scale)
                    .position(x: ground.x + 1.5 * scale, y: ground.y + 3.5 * scale)
                    .allowsHitTesting(false)
            }

            // Empty-ground actions sit below sprites so selecting a target never
            // places an invisible touch layer over a draggable object.
            if activeTool == .dig {
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("v6-garden-scene"))
                        .updating($digGestureActive) { _, active, _ in active = true }
                        .onChanged { value in
                            continueDigging(from: value.startLocation, to: value.location, size: size)
                        }
                        .onEnded { _ in
                            digStroke = V6DigStroke()
                        })
            } else if activeTool == .paving || selectedKind != nil || movingID != nil || editingFence {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { handleGroundTap($0, size: size) }
                    .gesture(DragGesture(minimumDistance: 3, coordinateSpace: .named("v6-garden-scene"))
                        .onChanged { value in
                            guard editingFence else { return }
                            updateFenceDraft(at: value.location, size: size)
                        }, isEnabled: editingFence)
            }

            if let drag = dragging {
                let anchor = V6GardenProjection.moveAnchor(for: drag.object,
                                                           translation: drag.translation, in: size)
                GardenPlacementPreview(kind: drag.object.kind, anchor: anchor,
                                       canPlace: store.canPlace(drag.object.kind, at: anchor,
                                                               moving: drag.object.id)
                        && (drag.object.id != store.current.environmentEvent?.plantID
                            || !store.isDemoTwo || V6DemoTwoGardenPolicy.isSuitable(anchor)), size: size, facesRight: drag.object.facesRight)
                    .allowsHitTesting(false)
            }

            ForEach(store.current.objects.sorted {
                $0.anchor.column + $0.anchor.row < $1.anchor.column + $1.anchor.row
            }) { object in
                gardenObject(object, size: size, date: date)
                    .opacity(bagDrag?.id == object.id ? 0 : 1)
            }
            ForEach(store.current.fences ?? []) { piece in
                V6FenceArtwork(piece: piece, size: size)
                    .allowsHitTesting(false)
                    .opacity(fenceDraft?.id == piece.id ? 0.25 : 1)
                    .zIndex(V6GardenProjection.depth(for: .init(column: piece.start.column, row: piece.start.row)) + 0.5)
                if editingFence {
                    let point = V6GardenProjection.point(forVertex: piece.start, in: size)
                    Button {
                        fenceDraft = piece
                        selectedFenceKind = piece.kind
                        selectedFenceAxis = piece.axis
                    } label: {
                        Image(systemName: "pencil").font(.caption.weight(.bold))
                            .frame(width: 26, height: 26).background(cream, in: Circle())
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(V6FullAreaButtonStyle()).foregroundStyle(ink)
                    .position(x: point.x, y: point.y - 40)
                    .zIndex(100)
                    .accessibilityLabel("编辑\(piece.kind.title)")
                }
            }
            if editingFence, let fenceDraft {
                V6FencePreview(piece: fenceDraft,
                               valid: fenceDraft.validationError(in: store.current, ignoring: fenceDraft.id) == nil,
                               size: size).zIndex(9_999)
            }
            V6CareEffectsFrame(playbacks: carePlaybacks, objects: store.current.objects,
                               size: size, date: date, plane: .abovePlant).zIndex(10_000)
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(name: "v6-garden-scene")
    }

    private func gardenObject(_ object: V6GardenObject, size: CGSize, date: Date) -> some View {
        let playback = carePlaybacks.first { $0.plantID == object.id }
        let displayed = playback?.artworkObject ?? object
        let careFrame = playback.map { V6CareMotion.frame($0.kind, at: date.timeIntervalSince($0.startedAt), reduceMotion: $0.reduceMotion) }
        let art = V6GardenArtworkGeometry.forObject(displayed, matchesPageFiveTrees: store.mode == .demo)
        let scale = V6GardenProjection.scale(in: size)
        let ground = V6GardenProjection.point(for: object, in: size)
        let translation = dragging.flatMap { $0.object.id == object.id ? $0.translation : nil } ?? .zero
        let lifted = liftedID == object.id
        let artX = art.offset.width * (object.mirrorsArtwork ? -1 : 1) * scale
        let position = CGPoint(x: ground.x + artX, y: ground.y + art.offset.height * scale)
        let button = Button {
            if activeTool == .water || activeTool == .fertilize {
                performCare(object, fertilize: activeTool == .fertilize)
            } else if activeTool == .move {
                selectObjectForMove(object)
            } else if object.kind == .birdStation {
                V6SoundEffects.shared.play(.bird)
                objectTapCounts[object.id, default: 0] += 1
                activeBirdID = object.id
            } else if object.kind == .observationDesk {
                useFurniture(.observationDesk)
            } else if object.kind == .lamp {
                toggleLamp(object.id)
            } else if object.id == store.current.environmentEvent?.plantID {
                inspectEnvironmentPlant()
            } else if object.kind.isPlant {
                if V6GardenResponsePolicy.wasJustCaredFor(object.lastCareAt, now: store.gardenNow) {
                    objectTapCounts[object.id, default: 0] += 1
                }
                selectedPlantID = selectedPlantID == object.id ? nil : object.id
                careFeedback = nil
            } else {
                selectedObject = object
            }
        } label: {
            V6GardenObjectArtwork(object: displayed, recoveryProgress:
                object.id == store.current.environmentEvent?.plantID ? store.demoTwoRecoveryProgress : nil)
                .frame(width: art.size.width * scale, height: art.size.height * scale)
                .rotationEffect(.radians(careFrame?.plantRotation ?? 0),
                                anchor: UnitPoint(x: 0.5 - artX / max(1, art.size.width * scale),
                                                  y: 0.5 - art.offset.height / max(1, art.size.height)))
                .modifier(V6GardenObjectResponse(object: object, taps: objectTapCounts[object.id, default: 0],
                                                lampIsOn: litLampIDs.contains(object.id),
                                                latestPhoto: store.latestRealGardenObservation?.photo,
                                                now: store.gardenNow, suppressCareResponse: playback != nil))
                .contentShape(V6GardenArtworkHitShape(asset: object.artworkAsset, mirrored: object.mirrorsArtwork,
                                                    bottomAligned: object.sceneArtwork != nil && !object.isEnvironmentArtwork,
                                                    fillsFrame: object.isEnvironmentArtwork && object.sceneArtwork == object.kind.definition?.garden?.environmentArtworks?["problem"]?.asset,
                                                    relaxed: (activeTool == .move && !object.kind.isPlant) || firstWaterTarget?.id == object.id))
                .scaleEffect(lifted && !reduceMotion ? 1.04 : 1, anchor: .bottom)
                .offset(y: lifted && !reduceMotion ? -12 * scale : 0)
                .shadow(color: .black.opacity(lifted ? 0.18 : 0),
                        radius: 6, y: 8)
                .animation(lifted ? V6Motion.pickUp(reduceMotion: reduceMotion)
                           : V6Motion.putDown(reduceMotion: reduceMotion), value: lifted)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) {
            if store.canHarvest(object.id) {
                Image(systemName: "leaf.circle.fill").font(.title2).symbolRenderingMode(.palette)
                    .foregroundStyle(.white, Color(red: 0.29, green: 0.57, blue: 0.28))
                    .offset(y: -10).allowsHitTesting(false)
            }
        }
        return gardenObjectControls(button, object: object, size: size)
        .anchorPreference(key: BirdStationAnchorKey.self, value: .bounds) { object.kind == .birdStation ? $0 : nil }
        .anchorPreference(key: FurnitureGuideAnchors.self, value: .bounds) { object.kind == .stool ? [.placedStool: $0] : [:] }
        .position(position)
        .offset(translation)
        .zIndex(lifted ? 10_000 : V6GardenProjection.depth(for: object.anchor))
        .allowsHitTesting(activeTool != .dig && activeTool != .paving && selectedKind == nil && !editingFence)
        .accessibilityLabel(object.kind.title)
        .accessibilityHint(activeTool == .move ? "拖动后松手放置，也可选择后轻点新位置"
            : firstWaterTarget?.id == object.id ? "轻点给银杏浇水"
            : object.kind == .birdStation ? "轻点与小鸟互动，再进入商店；长按可移动或收回"
            : object.kind == .observationDesk ? "打开最近实拍的观察日志；长按可移动或收回"
            : object.kind == .lamp ? "轻点切换暖光；长按可移动或收回" : "查看操作")
        .accessibilityAction(named: "选择移动") {
            activeTool = .move
            movingID = object.id
            store.feedback = "点选新的位置"
        }
    }

    @ViewBuilder
    private func gardenObjectControls(_ button: some View, object: V6GardenObject, size: CGSize) -> some View {
        if activeTool == .move {
            button.highPriorityGesture(moveGesture(for: object, size: size)
                .exclusively(before: TapGesture().onEnded { selectObjectForMove(object) }))
        } else {
            button.contextMenu {
                if !object.kind.isPlant {
                    if object.kind == .birdStation { Button("打开小鸟商店") { useFurniture(.birdStation) } }
                    if object.kind == .observationDesk { Button("打开观察手账") { useFurniture(.observationDesk) } }
                    Button("移动") { activeTool = .move; movingID = object.id }
                    Button("翻转方向") { perform { try store.rotate(object.id) } }
                    Button("收回背包") { perform { try store.retrieve(object.id) } }
                }
                if object.kind.isPlant {
                    if object.id == store.current.environmentEvent?.plantID {
                        Button("查看环境线索", action: inspectEnvironmentPlant)
                    } else { Button("查看分身", action: onTwin) }
                    Button("移动") { activeTool = .move; movingID = object.id }
                    Button("收回背包") { perform { try store.retrieve(object.id) } }
                    if store.canHarvest(object.id) {
                        Button("收获种实") { perform(sound:.harvest) { try store.harvest(object.id) } }
                    }
                }
            }
        }
    }

    private func selectObjectForMove(_ object: V6GardenObject) {
        movingID = object.id
        store.feedback = "拖动物品调整位置，或点选新位置"
        if object.id == store.current.environmentEvent?.plantID { showingEnvironmentHint = true }
    }

    private func moveGesture(for object: V6GardenObject, size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("v6-garden-scene"))
            .updating($activeMoveID) { _, active, _ in active = object.id }
            .onChanged { value in
                guard dragging == nil || dragging?.object.id == object.id else { return }
                if dragging == nil {
                    liftedID = object.id
                    movingID = object.id
                    store.feedback = nil
                    if object.id == store.current.environmentEvent?.plantID { showingEnvironmentHint = true }
                }
                // Use translation from the grab point, not the finger's absolute
                // location: the item follows 1:1 and never jumps under the hand.
                var transaction = Transaction()
                transaction.animation = nil
                withTransaction(transaction) {
                    dragging = GardenDrag(object: object, translation: value.translation)
                }
            }
            .onEnded { value in
                guard dragging?.object.id == object.id else { return }
                let anchor = V6GardenProjection.moveAnchor(for: object,
                                                           translation: value.translation, in: size)
                withAnimation(V6Motion.putDown(reduceMotion: reduceMotion)) {
                    do {
                        try store.move(object.id, to: anchor)
                        V6SoundEffects.shared.play(.place)
                        moveSuccess += 1
                    } catch {
                        store.feedback = error.localizedDescription
                        moveFailure += 1
                    }
                    dragging = nil
                    liftedID = nil
                    movingID = nil
                }
            }
    }

    private func cancelDrag() {
        withAnimation(V6Motion.putDown(reduceMotion: reduceMotion)) {
            dragging = nil
            liftedID = nil
            movingID = nil
        }
    }

    private func handleGroundTap(_ point: CGPoint, size: CGSize) {
        if editingFence {
            updateFenceDraft(at: point, size: size)
            return
        }
        let cell = V6GardenProjection.cell(at: point, in: size)
        guard V6ExperienceSnapshot.isValid(cell) else { return }
        if let kind = selectedKind {
            let anchor = V6GardenProjection.anchor(at: point, kind: kind, in: size)
            do {
                try store.placeFromBag(kind, at: anchor)
                finishFurniturePlacement(kind)
                V6SoundEffects.shared.play(kind.isPlant ? .plant : .place)
                selectedKind = nil
                activeTool = .inspect
            } catch { store.feedback = error.localizedDescription }
        } else if let movingID,
                  let object = store.current.objects.first(where: { $0.id == movingID }) {
            let anchor = V6GardenProjection.anchor(at: point, kind: object.kind, facesRight: object.facesRight, in: size)
            withAnimation(V6Motion.putDown(reduceMotion: reduceMotion)) {
                do {
                    try store.move(movingID, to: anchor)
                    V6SoundEffects.shared.play(.place)
                    self.movingID = nil
                } catch { store.feedback = error.localizedDescription }
            }
        } else if activeTool == .paving {
            perform { try store.pave(selectedGround, at: cell) }
        }
    }

    private func continueDigging(from start: CGPoint, to point: CGPoint, size: CGSize) {
        guard activeTool == .dig, !digStroke.stopped else { return }
        let spacing = max(2, 4 * V6GardenProjection.scale(in: size))
        let cellAt: (CGPoint) -> V6GardenCell = { V6GardenProjection.cell(at: $0, in: size) }
        let cells = digStroke.cells(from: start, to: point, spacing: spacing, cellAt: cellAt)
        do {
            let dug = try store.digContinuously(cells)
            for cell in dug {
                V6SoundEffects.shared.play(.dig)
                digPlaybacks.append(.init(cell: cell, startedAt: Date(), reduceMotion: reduceMotion))
            }
            if !store.isCompetition, store.current.points < 2 {
                digStroke.stopped = true
                store.feedback = V6GardenCommandError.insufficientPoints.localizedDescription
            }
        } catch {
            digStroke.stopped = true
            store.feedback = error.localizedDescription
        }
    }

    private var showsGrid: Bool {
        activeTool == .dig || activeTool == .paving || activeTool == .move
            || selectedKind != nil || showingBag || editingFence
    }

    private func bagDragPreview(_ drag: BagDrag, size: CGSize) -> some View {
        let object = drag.object
        let art = V6GardenArtworkGeometry.forObject(object, matchesPageFiveTrees: store.mode == .demo)
        let scale = V6GardenProjection.scale(in: size)
        let ground = CGPoint(x: drag.center.x - art.offset.width * scale,
                             y: drag.center.y - art.offset.height * scale - gardenSceneOffset(in: size))
        let anchor = V6GardenProjection.anchor(at: ground, kind: drag.kind, in: size)
        return ZStack(alignment: .topLeading) {
            if !drag.settling {
                GardenPlacementPreview(kind: drag.kind, anchor: anchor,
                                       canPlace: store.canPlace(drag.kind, at: anchor), size: size)
                    .offset(y: gardenSceneOffset(in: size))
            }
            V6GardenObjectArtwork(object: object)
                .frame(width: art.size.width * scale, height: art.size.height * scale)
                .scaleEffect(drag.settling || reduceMotion ? 1 : 1.04)
                .shadow(color: .black.opacity(drag.settling ? 0 : 0.18), radius: 6, y: 8)
                .position(x: drag.center.x, y: drag.center.y - (drag.settling || reduceMotion ? 0 : 12 * scale))
        }.frame(width: size.width, height: size.height)
    }

    private func bagGesture(_ kind: V6GardenObjectKind) -> V6PlacementPan {
        V6PlacementPan(upwardOnly: true, coordinateSpace: "v6-bag-drag") { value in
            if value.state == .began {
                guard showingBag, bagDrag?.settling != false, let frame = bagFrames[kind] else { return }
                let object = store.inventoryObject(for: kind)
                let center = CGPoint(x: frame.midX, y: frame.midY)
                bagDrag = BagDrag(object: object, center: center, start: center, grabLift: bagGrabLift(for: object))
                store.feedback = nil
            }
            guard let drag = bagDrag, drag.kind == kind, !drag.settling else { return }
            switch value.state {
            case .began, .changed, .ended:
                let point = CGPoint(x: drag.start.x + value.translation.width + drag.grabLift.width,
                                    y: drag.start.y + value.translation.height + drag.grabLift.height)
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { bagDrag?.center = point }
                if value.state == .ended { releaseBagDrag(overGarden: !bagPanelFrame.contains(value.location)) }
            case .cancelled, .failed:
                bagDrag = nil
            default: break
            }
        }
    }

    /// Artwork frames are larger than the item they show (a seed mound sits at the bottom of a
    /// tree-sized frame), so the drag is anchored on the ground point rather than the frame centre.
    private func bagGrabLift(for object: V6GardenObject) -> CGSize {
        guard let size = sceneSize else { return .zero }
        let art = V6GardenArtworkGeometry.forObject(object, matchesPageFiveTrees: store.mode == .demo)
        let scale = V6GardenProjection.scale(in: size)
        let lift = CGSize(width: art.offset.width * scale, height: art.offset.height * scale)
        return lift.width.isFinite && lift.height.isFinite ? lift : .zero
    }

    private func releaseBagDrag(overGarden: Bool) {
        guard let drag = bagDrag else { return }
        // Image measurements and gestures share the full-screen coordinate
        // space, so the item retains the original grab point when leaving the bag.
        guard let size = sceneSize else { bagDrag = nil; return }
        let object = drag.object
        let art = V6GardenArtworkGeometry.forObject(object, matchesPageFiveTrees: store.mode == .demo)
        let scale = V6GardenProjection.scale(in: size)
        let point = CGPoint(x: drag.center.x - art.offset.width * scale,
                            y: drag.center.y - art.offset.height * scale - gardenSceneOffset(in: size))
        let anchor = V6GardenProjection.anchor(at: point, kind: drag.kind, in: size)
        var target = drag.start
        if overGarden {
            do {
                try store.placeFromBag(drag.kind, at: anchor, id: drag.id)
                finishFurniturePlacement(drag.kind)
                V6SoundEffects.shared.play(drag.kind.isPlant ? .plant : .place)
                var placed = object
                placed.anchor = anchor
                let ground = V6GardenProjection.point(for: placed, in: size)
                target = CGPoint(x: ground.x + art.offset.width * scale,
                                 y: ground.y + art.offset.height * scale + gardenSceneOffset(in: size))
                moveSuccess += 1
            } catch {
                store.feedback = error.localizedDescription
                moveFailure += 1
            }
        }
        withAnimation(V6Motion.putDown(reduceMotion: reduceMotion)) {
            bagDrag?.center = target
            bagDrag?.settling = true
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 120 : 250))
            if bagDrag?.id == drag.id { bagDrag = nil }
        }
    }

    private var inventoryPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            V6PageHeader(title: "背包", onBack: {
                showingBag = false
                activeTool = .inspect
            }, horizontalInset: 0, prefersNativePop: false, verticalInset: 0)
            HStack(spacing: 9) {
                ForEach([GardenTool.seeds, .furniture], id: \.self) { category in
                    Button(action: { activeTool = category; showingMaterials = false }) {
                        Text(category.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(activeTool == category && !showingMaterials ? .white : ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(activeTool == category && !showingMaterials ? ink : mint, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(activeTool == category && !showingMaterials ? .isSelected : [])
                }
                Button(action: { showingMaterials = true }) {
                    Text("收获")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(showingMaterials ? .white : ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(showingMaterials ? ink : mint, in: Capsule())
                        .contentShape(Rectangle())
                }
                .accessibilityAddTraits(showingMaterials ? .isSelected : [])
            }
            .buttonStyle(V6FullAreaButtonStyle())
            if !showingMaterials && !availableInventory.isEmpty {
                Label("轻点后再点花园空位，或向上拖进花园", systemImage: "hand.draw")
                    .font(.caption).foregroundStyle(ink.opacity(0.75))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 9) {
                    if activeTool == .furniture && !showingMaterials {
                        Button { beginFenceEditing() } label: {
                            VStack(spacing: 4) {
                                Image("V6FenceStraight").resizable().scaledToFit().frame(width: 60, height: 47)
                                Text("围栏").font(.caption.weight(.semibold))
                                Text("自由拼接").font(.caption2).foregroundStyle(coral)
                            }.foregroundStyle(ink).frame(width: 92, height: 92)
                                .background(.white, in: RoundedRectangle(cornerRadius: 13))
                        }.buttonStyle(V6FullAreaButtonStyle())
                    }
                    ForEach(showingMaterials ? [] : availableInventory, id: \.self) { kind in
                        Button {
                            guard bagDrag == nil else { return }
                            selectedKind = kind
                            showingBag = false
                            store.feedback = "点选花园里的空位摆放 \(kind.title)"
                        } label: {
                            VStack(spacing: 4) {
                                Image(kind.imageName(for: store.inventoryObject(for: kind).growth))
                                    .resizable().scaledToFit()
                                    .frame(width: 60, height: 47)
                                    .background {
                                        GeometryReader { geometry in
                                            Color.clear.preference(key: BagImageFrames.self,
                                                value: [kind: geometry.frame(in: .named("v6-bag-drag"))])
                                        }
                                    }
                                Text(kind.title).font(.caption.weight(.semibold)).lineLimit(1)
                                Text("×\(store.current.inventory[kind, default: 0]) · \(kind.footprint.columns)×\(kind.footprint.rows)")
                                    .font(.caption2)
                            }
                            .foregroundStyle(ink)
                            .frame(width: 92, height: 92)
                            .background(.white, in: RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(V6FullAreaButtonStyle())
                        .anchorPreference(key: FurnitureGuideAnchors.self, value: .bounds) { kind == .stool ? [.bagItem: $0] : [:] }
                        .accessibilityIdentifier("garden-inventory-\(kind.rawValue)")
                        .gesture(bagGesture(kind))
                        .opacity(bagDrag?.kind == kind ? 0.35 : 1)
                        .accessibilityHint("轻点后选择位置，或向上拖入花园")
                    }
                    if showingMaterials, let catalog = V6HarvestCatalog.shared {
                        ForEach(catalog.materials.filter { store.harvestMaterials[$0.id, default: 0] > 0 }) { material in
                            VStack(spacing: 4) {
                                V6HarvestMaterialArtwork(materialID: material.id).frame(width: 48, height: 47)
                                Text(material.title).font(.caption.weight(.semibold))
                                Text("×\(store.harvestMaterials[material.id, default: 0])").font(.caption2)
                            }.foregroundStyle(ink).frame(width: 92, height: 92)
                                .background(.white, in: RoundedRectangle(cornerRadius: 13))
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("garden-material-\(material.id)")
                        }
                    }
                    if (showingMaterials && !store.harvestMaterials.values.contains(where: { $0 > 0 })) || (availableInventory.isEmpty && activeTool != .furniture && !showingMaterials) {
                        Text(showingMaterials ? "还没有收获 · 收集的果实、种实会出现在这里" : "还没有可摆放的种子")
                            .font(.subheadline)
                            .foregroundStyle(ink)
                            .frame(minHeight: 92)
                    }
                }
            }
            .frame(height: 104)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 15).padding(.top, 6).padding(.bottom, 15)
        .background(cream, in: RoundedRectangle(cornerRadius: 25))
        .overlay { RoundedRectangle(cornerRadius: 25).stroke(ink.opacity(0.3)) }
        .v6BackSwipeSurface(resetOn:showingBag, revealsUnderlyingPage:true)
    }

    private var availableInventory: [V6GardenObjectKind] {
        V6GardenObjectKind.allCases.filter { kind in
            store.current.inventory[kind, default: 0] > 0
                && (activeTool == .furniture ? !kind.isPlant : kind.isPlant)
        }
    }

    private var pavingPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("铺地").font(.headline)
                Spacer()
                Button("完成布置") { activeTool = .inspect }
                    .font(.subheadline.weight(.semibold))
            }
            Text("铺设小路或恢复草地；需要耕地时，请使用开垦工具。")
                .font(.footnote)
                .foregroundStyle(ink.opacity(0.72))
            HStack(spacing: 8) {
                ForEach(V6GardenGround.pavingOptions) { ground in
                    Button {
                        selectedGround = ground
                    } label: {
                        VStack(spacing: 4) {
                            Image(ground.imageName)
                                .resizable().scaledToFit().frame(height: 35)
                            Text(ground == .grass ? "恢复草地" : ground.title).font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(ink)
                        .frame(maxWidth: .infinity, minHeight: 74)
                        .background(.white, in: RoundedRectangle(cornerRadius: 14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(selectedGround == ground ? coral : ink.opacity(0.15),
                                        lineWidth: selectedGround == ground ? 2 : 1)
                        }
                    }
                    .buttonStyle(V6FullAreaButtonStyle())
                }
            }
        }
        .foregroundStyle(ink)
        .padding(15)
        .background(cream, in: RoundedRectangle(cornerRadius: 25))
    }

    private func beginFenceEditing() {
        showingBag = false
        toolsOpen = false
        activeTool = .inspect
        selectedKind = nil
        editingFence = true
        fenceDraft = nil
        store.feedback = nil
    }

    private func updateFenceDraft(at point: CGPoint, size: CGSize) {
        let vertex = V6GardenProjection.vertex(at: point, in: size)
        if fenceDraft == nil {
            fenceDraft = V6FencePiece(kind: selectedFenceKind, start: vertex, axis: selectedFenceAxis)
        } else {
            fenceDraft?.start = vertex
        }
    }

    private var fencePanel: some View {
        V6FencePanel(kind: $selectedFenceKind, axis: $selectedFenceAxis,
                     count: store.current.fences?.count ?? 0,
                     hasDraft: fenceDraft != nil,
                     isEditing: (store.current.fences ?? []).contains { $0.id == fenceDraft?.id },
                     feedback: store.feedback,
                     onPlace: {
                         guard let draft = fenceDraft else { return }
                         do {
                             try store.putFence(draft)
                             moveSuccess += 1
                             let next = draft.start.offset(column: selectedFenceAxis == .column ? 2 : 0,
                                                           row: selectedFenceAxis == .row ? 2 : 0)
                             fenceDraft = V6FencePiece(kind: selectedFenceKind, start: next, axis: selectedFenceAxis)
                         } catch { store.feedback = error.localizedDescription; moveFailure += 1 }
                     }, onRemove: {
                         guard let draft = fenceDraft else { return }
                         perform { try store.removeFence(draft.id) }
                         fenceDraft = nil
                     }, onDone: {
                         fenceDraft = nil
                         editingFence = false
                     })
            .onChange(of: selectedFenceKind) { _, kind in fenceDraft?.kind = kind }
            .onChange(of: selectedFenceAxis) { _, axis in fenceDraft?.axis = axis }
    }

    private var dock: some View {
        ZStack(alignment: .bottom) {
            GardenDockShape()
                .fill(cream.opacity(0.76))
                .overlay { GardenDockShape().stroke(.white.opacity(0.8), lineWidth: 1) }
            HStack(alignment: .bottom) {
                dockItem("V6NavBook", "图鉴", action: onBook)
                Spacer()
                Button(action: {
                    if showsFreeExplorationGuide {
                        guard store.acknowledgeGardenWrapUp() else { return }
                        showsFreeExplorationGuide = false
                    }
                    onExplore()
                }) {
                    VStack(spacing: 4) {
                        Image("V6NavCamera")
                            .resizable().scaledToFit().frame(width: 34, height: 34)
                            .frame(width: 62, height: 62)
                            .background(coral, in: Circle())
                            .overlay { Circle().stroke(.white, lineWidth: 4) }
                        Text("拍照探索").font(.subheadline.weight(.bold))
                    }
                }
                .buttonStyle(V6FullAreaButtonStyle())
                .accessibilityLabel("拍照探索")
                .accessibilityIdentifier("garden-photo-explore")
                .anchorPreference(key: FreeExplorationAnchorKey.self, value: .bounds) { $0 }
                Spacer()
                dockItem("V6NavTwin", "分身", action: onTwin)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 45)
            .padding(.bottom, 24)
        }
        .frame(height: 125)
    }

    private func dockItem(_ image: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(image).resizable().scaledToFit().frame(width: 34, height: 34)
                Text(title).font(.caption.weight(.semibold))
            }
            .frame(width: 64, height: 67)
        }
        .buttonStyle(V6FullAreaButtonStyle())
        .accessibilityLabel(title)
    }

    private func setShopVisible(_ visible: Bool) {
        withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
            if !visible { postponedShopGuide = true }
            showingShop = visible
        }
    }

    private func perform(sound:V6SoundCue = .place,_ action: () throws -> Void) {
        do { try action();V6SoundEffects.shared.play(sound) }
        catch { store.feedback = error.localizedDescription;V6SoundEffects.shared.play(.notice) }
    }
}

// The Page 2 reference frame is 393×852. The center of Grass-R0-C0 is
// (196, 322); every neighboring cell moves 24 points horizontally and
// 12 points vertically. Rendering and hit testing share this transform.
enum V6GardenProjection {
    /// Move the entire demo scene by one 48×24 diamond's height. Its logical
    /// cells stay unchanged, keeping Page 5 occupancy and placement valid.
    static func demoSceneOffset(in size: CGSize) -> CGFloat {
        -24 * scale(in: size)
    }

    static func scale(in size: CGSize) -> CGFloat {
        max(size.width / 393, size.height / 852)
    }

    private static func origin(in size: CGSize) -> CGPoint {
        let factor = scale(in: size)
        return CGPoint(x: (size.width - 393 * factor) / 2 + V6GardenLayout.origin.x * factor,
                       y: (size.height - 852 * factor) / 2 + V6GardenLayout.origin.y * factor)
    }

    // New upper-lawn cells can have negative coordinates. Keep every sprite
    // above the soil and ground touch layer while preserving back-to-front order.
    private static let minimumCellDepth = V6GardenLayout.cells.map { $0.column + $0.row }.min() ?? 0
    static func depth(for cell: V6GardenCell) -> Double {
        Double(cell.column + cell.row - minimumCellDepth + 1)
    }

    static func point(for cell: V6GardenCell, in size: CGSize) -> CGPoint {
        let factor = scale(in: size)
        let origin = origin(in: size)
        return CGPoint(x: origin.x + CGFloat(cell.column - cell.row) * 24 * factor,
                       y: origin.y + CGFloat(cell.column + cell.row) * 12 * factor)
    }

    static func point(for object: V6GardenObject, in size: CGSize) -> CGPoint {
        let footprint = object.footprint
        let center = V6GardenCell(column: object.anchor.column, row: object.anchor.row)
        let anchor = point(for: center, in: size)
        let factor = scale(in: size)
        return CGPoint(x: anchor.x + CGFloat(footprint.columns - footprint.rows) * 12 * factor,
                       y: anchor.y + CGFloat(footprint.columns + footprint.rows - 2) * 6 * factor)
    }

    static func cell(at point: CGPoint, in size: CGSize) -> V6GardenCell {
        let factor = scale(in: size)
        let origin = origin(in: size)
        let diagonalX = (point.x - origin.x) / (24 * factor)
        let diagonalY = (point.y - origin.y) / (12 * factor)
        return V6GardenCell(column: Int(round((diagonalX + diagonalY) / 2)),
                            row: Int(round((diagonalY - diagonalX) / 2)))
    }

    static func anchor(at point: CGPoint, kind: V6GardenObjectKind, facesRight: Bool = false, in size: CGSize) -> V6GardenCell {
        let factor = scale(in: size)
        let origin = origin(in: size)
        let diagonalX = (point.x - origin.x) / (24 * factor)
        let diagonalY = (point.y - origin.y) / (12 * factor)
        let footprint = V6GardenObject(kind: kind, anchor: .init(column: 0, row: 0), facesRight: facesRight).footprint
        return V6GardenCell(
            column: Int(round((diagonalX + diagonalY) / 2 - CGFloat(footprint.columns - 1) / 2)),
            row: Int(round((diagonalY - diagonalX) / 2 - CGFloat(footprint.rows - 1) / 2))
        )
    }

    static func moveAnchor(for object: V6GardenObject, translation: CGSize, in size: CGSize) -> V6GardenCell {
        let ground = point(for: object, in: size)
        return anchor(at: CGPoint(x: ground.x + translation.width,
                                  y: ground.y + translation.height), kind: object.kind, facesRight: object.facesRight, in: size)
    }

    static func diamond(for cell: V6GardenCell, in size: CGSize) -> Path {
        let center = point(for: cell, in: size)
        let factor = scale(in: size)
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - 12 * factor))
        path.addLine(to: CGPoint(x: center.x + 24 * factor, y: center.y))
        path.addLine(to: CGPoint(x: center.x, y: center.y + 12 * factor))
        path.addLine(to: CGPoint(x: center.x - 24 * factor, y: center.y))
        path.closeSubpath()
        return path
    }
}

private struct GardenDrag {
    let object: V6GardenObject
    let translation: CGSize
}

private struct BagDrag {
    let object: V6GardenObject
    var id: UUID { object.id }
    var kind: V6GardenObjectKind { object.kind }
    var center: CGPoint
    let start: CGPoint
    /// Offset from the finger to the artwork centre, chosen so the item's ground
    /// footprint sits under the finger and its artwork stays visible above it.
    var grabLift: CGSize = .zero
    var settling = false
}

private struct BagImageFrames: PreferenceKey {
    static let defaultValue: [V6GardenObjectKind: CGRect] = [:]
    static func reduce(value: inout [V6GardenObjectKind: CGRect], nextValue: () -> [V6GardenObjectKind: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct GardenPlacementPreview: View {
    let kind: V6GardenObjectKind
    let anchor: V6GardenCell
    let canPlace: Bool
    let size: CGSize
    var facesRight = false

    var body: some View {
        Canvas { context, _ in
            let footprint = V6GardenObject(kind: kind, anchor: anchor, facesRight: facesRight).footprint
            let color = canPlace ? Color(red: 0, green: 0.58, blue: 0.59) : .red
            for row in 0..<footprint.rows {
                for column in 0..<footprint.columns {
                    let cell = V6GardenCell(column: anchor.column + column, row: anchor.row + row)
                    let path = V6GardenProjection.diamond(for: cell, in: size)
                    context.fill(path, with: .color(color.opacity(0.28)))
                    context.stroke(path, with: .color(color.opacity(0.85)), lineWidth: 1.2)
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

private struct GardenGrid: View, Equatable {
    var hiddenSoil: Set<V6GardenCell> = []
    let dug: Set<V6GardenCell>
    let paved: Set<V6GardenCell>
    let showsGrid: Bool
    let size: CGSize
    let usesPageFivePaths: Bool
    var excludedCells: Set<V6GardenCell> = []

    var body: some View {
        Canvas { context, _ in
            let factor = V6GardenProjection.scale(in: size)
            for cell in V6GardenLayout.orderedCells {
                guard !excludedCells.contains(cell) else { continue }
                let center = V6GardenProjection.point(for: cell, in: size)
                if dug.contains(cell) {
                    if !hiddenSoil.contains(cell) {
                        V6GardenSoilRenderer.draw(in: context, cell: cell, center: center, factor: factor, dug: dug)
                    }
                } else if paved.contains(cell) {
                    if usesPageFivePaths {
                        context.draw(Image("V6DemoPath"),
                                     in: CGRect(x: center.x - 24 * factor, y: center.y - 13 * factor,
                                                width: 49 * factor, height: 27 * factor))
                    } else {
                        context.draw(Image("GardenGroundPath"),
                                     in: CGRect(x: center.x - 30.3 * factor,
                                                y: center.y - 29.6 * factor,
                                                width: 60.6 * factor, height: 56.4 * factor))
                    }
                }
                if showsGrid && !dug.contains(cell) && !paved.contains(cell) {
                    // Fade only the outer rows; every tile keeps the same 48×24 geometry.
                    var grid = context
                    grid.opacity = V6GardenLayout.edgeOpacity(for: cell)
                    // Original SVG includes the 0.82 pt stroke outside the 48×24 cell.
                    grid.draw(Image("GardenGridCell"),
                                 in: CGRect(x: center.x - 24.41 * factor,
                                            y: center.y - 12.41 * factor,
                                            width: 48.82 * factor, height: 24.82 * factor))
                }
            }
        }
        .frame(width: size.width, height: size.height)
    }

}

private struct GardenDockShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let edgeY = rect.height * 0.60
        path.move(to: CGPoint(x: rect.minX, y: edgeY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: edgeY),
                          control: CGPoint(x: rect.midX, y: -edgeY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

struct V6GardenObjectArtwork: View {
    let object: V6GardenObject
    var recoveryProgress: Double? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            let sourceSize = UIImage(named: object.artworkAsset)?.size ?? CGSize(width: 1, height: 1)
            let aspect = sourceSize.width / max(1, sourceSize.height)
            let width = min(geometry.size.width, geometry.size.height * aspect)
            let height = width / aspect
            if object.isEnvironmentArtwork,
               let artworks = object.kind.definition?.garden?.environmentArtworks,
               let problem = artworks["problem"]?.asset, let recovered = artworks["recovered"]?.asset {
                let progress = object.sceneArtwork == recovered ? 1 : (recoveryProgress ?? 0)
                ZStack {
                    Image(problem).resizable().scaledToFill().opacity(1 - progress)
                    Image(recovered).resizable().scaledToFit().opacity(progress)
                }
                .frame(width: geometry.size.width, height: geometry.size.height).clipped()
                .scaleEffect(x: object.mirrorsArtwork ? -1 : 1)
                .animation(reduceMotion ? nil : .linear(duration: 0.25), value: progress)
                .accessibilityHidden(true)
            } else { Image(object.artworkAsset)
                .resizable()
                .interpolation(.high)
                .frame(width: width, height: height)
                .saturation(artworkSaturation)
                .scaleEffect(x: object.mirrorsArtwork ? -1 : 1)
                .position(x: geometry.size.width / 2,
                          y: object.sceneArtwork == nil ? geometry.size.height / 2 : geometry.size.height - height / 2)
                .accessibilityHidden(true)
            }
        }
    }

    private var artworkSaturation: Double {
        switch object.kind {
        case .fountain, .cherry, .hydrangea, .rose, .sunflower, .dandelion, .flowerbox: 0.90
        default: 1
        }
    }
}

struct V6GardenScenePreview: View {
    let objects: [V6GardenObject]
    var dug: Set<V6GardenCell> = []
    var paved: Set<V6GardenCell> = []
    var usesPageFivePaths = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                V6GardenBackdrop()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                GardenGrid(dug: dug, paved: paved, showsGrid: false, size: geometry.size,
                           usesPageFivePaths: usesPageFivePaths)
                ForEach(objects.sorted {
                    V6GardenProjection.point(for: $0, in: geometry.size).y
                        < V6GardenProjection.point(for: $1, in: geometry.size).y
                }) { object in
                    let art = V6GardenArtworkGeometry.forObject(object, matchesPageFiveTrees: usesPageFivePaths)
                    let scale = V6GardenProjection.scale(in: geometry.size)
                    let ground = V6GardenProjection.point(for: object, in: geometry.size)
                    V6GardenObjectArtwork(object: object)
                        .frame(width: art.size.width * scale, height: art.size.height * scale)
                        .position(x: ground.x + art.offset.width * scale * (object.mirrorsArtwork ? -1 : 1),
                                  y: ground.y + art.offset.height * scale)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
        }
    }
}

/// A guide arrow that turns to face its target, whichever side of the card the target is on.
struct V6GuideArrow: View {
    let angle: Angle
    var font: Font = .title2.bold()

    init(from origin: CGPoint, to target: CGPoint, font: Font = .title2.bold()) {
        angle = Self.angle(from: origin, to: target)
        self.font = font
    }

    var body: some View {
        Image(systemName: "arrow.up").font(font)
            .rotationEffect(angle)
            .accessibilityHidden(true)
    }

    /// The clockwise turn that makes an upward arrow at `origin` face `target`.
    static func angle(from origin: CGPoint, to target: CGPoint) -> Angle {
        let dx = target.x - origin.x, dy = target.y - origin.y
        guard dx.isFinite, dy.isFinite, dx != 0 || dy != 0 else { return .zero }
        return .radians(atan2(dx, -dy))
    }
}

/// Places a guide card beside a highlighted target: below it when there is room, otherwise
/// above, shifted sideways toward it, with its arrow at the card edge nearest the target.
struct V6GuideCardLayout {
    let center: CGPoint
    let width: CGFloat
    let isBelowTarget: Bool
    private let arrowPoint: CGPoint
    private let target: CGPoint
    private let arrowLeading: CGFloat

    init(target frame: CGRect, viewport: CGSize, width proposedWidth: CGFloat,
         height: CGFloat, gap: CGFloat = 16, margin: CGFloat = 24, bottomReserve: CGFloat = 100) {
        let width = max(0, proposedWidth)
        self.width = width
        target = CGPoint(x: frame.midX, y: frame.midY)
        isBelowTarget = frame.maxY + gap + height <= viewport.height - bottomReserve
            || frame.minY - gap - height < margin
        let y = isBelowTarget ? frame.maxY + gap + height / 2 : frame.minY - gap - height / 2
        let halfWidth = width / 2
        let x = viewport.width > 2 * (halfWidth + margin)
            ? min(max(frame.midX, halfWidth + margin), viewport.width - halfWidth - margin)
            : viewport.width / 2
        center = CGPoint(x: x, y: y)
        // Keep the arrow inside the card's rounded corners, as close to the target as possible.
        let inset: CGFloat = 32
        let arrowX = width > 2 * inset ? min(max(frame.midX, x - halfWidth + inset), x + halfWidth - inset) : x
        arrowPoint = CGPoint(x: arrowX, y: isBelowTarget ? y - height / 2 + 30 : y + height / 2 - 30)
        arrowLeading = arrowX - (x - halfWidth)
    }

    /// The arrow, laid out across the card's width so it sits under or over the target.
    var arrow: some View {
        V6GuideArrow(from: arrowPoint, to: target)
            .frame(width: 28, height: 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, max(0, arrowLeading - 16 - 14))
    }
}
