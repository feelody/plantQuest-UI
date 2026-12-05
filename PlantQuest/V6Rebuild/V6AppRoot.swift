import PlantQuestContracts
import PlantQuestIntegration
import SwiftUI

private enum V6Route: Hashable {
    case explore, book, twin, badges
    case archive(UUID?), memoryTree(UUID?), twinDetail(UUID), growth(UUID, UUID?), journeyLetter(UUID), speciesTwins(V6GardenObjectKind)
    case bookDetail(V6GardenObjectKind), revisit(UUID, V6RevisitIntent, UUID?), timeline(UUID), letterRecord(UUID, UUID)
    case resumeDiscovery(UUID)
    case stageReference(V6GardenObjectKind)
    case account, city, friends, friendInvite, publicGarden, publicPreview(Bool), publicEnabled, friendGarden, letter
}

struct V6AppRoot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = V6ExperienceStore()
    @StateObject private var cloud = V6CloudAccount()
    @State private var path: [V6Route] = []
    @AppStorage("plantquest.observation.notifications") private var observationNotifications = false
    @State private var showsProfile = false
    @State private var enteredMode: V6ExperienceMode?
    @State private var didAttemptSessionRestore = false
    @State private var isRestoringSavedSession = true
    @State private var choosingOpeningCity = false
    @State private var openingForward = true
    @State private var showsLetter = false
    @State private var companionExplanation: String?
    /// The reward modal waits a moment after it becomes eligible, so the action that
    /// earned it (planting, digging, a care effect) is seen landing first.
    @State private var presentedRewardID: UUID?
    @State private var showsLegacyImportConsent = false
    @State private var openingTransitionFinished = false
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.34, dampingFraction: 1))) private var profileDrag: CGFloat = 0

    var body: some View {
        accountContent
        .task {
            guard !didAttemptSessionRestore else { return }
            didAttemptSessionRestore = true
            if cloud.session != nil { connectCloudAccount(restoringSession: true) }
            else { isRestoringSavedSession = false }
        }
        .task(id: "\(scenePhase)-\(enteredMode != nil)-\(store.observationRefreshID)-\(observationNotifications)") {
            guard scenePhase == .active, enteredMode != nil else { return }
            do {
                while !Task.isCancelled {
                    try store.refreshObservationInvitations()
                    try await store.refreshObservationWeather()
                    await V6ObservationNotifications.synchronize(enabled: observationNotifications, reminders: store.observationReminders)
                    try await Task.sleep(for: .seconds(60))
                }
            } catch is CancellationError { }
            catch { store.feedback = "观察线索暂未更新，稍后会再试。" }
        }
        .task(id: V6ObservationNotificationPlan(enabled: observationNotifications && enteredMode != nil,
                                               reminders: store.observationReminders)) {
            await V6ObservationNotifications.synchronize(enabled: observationNotifications && enteredMode != nil,
                                                        reminders: store.observationReminders)
        }
        .overlay(alignment: .bottom) {
            if enteredMode == .formal, let notice = cloud.syncNotice {
                Label(notice,systemImage:cloud.syncing ? "arrow.triangle.2.circlepath" : cloud.online ? "checkmark.icloud" : "icloud.slash")
                    .font(.caption.weight(.semibold)).padding(.horizontal,14).padding(.vertical,9)
                    .foregroundStyle(V6ProfileStyle.ink).background(V6ProfileStyle.paper,in:Capsule())
                    .padding(.bottom,12).allowsHitTesting(false)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .onChange(of: store.mode) { _, _ in companionExplanation = nil }
        .onChange(of: store.needsOpeningCity) { _, needsCity in
            if needsCity, enteredMode == .competition, store.isCompetition { choosingOpeningCity = true }
        }
        .environmentObject(store)
        .environmentObject(cloud)
        .environment(\.v6BackSwipeEnabled,
                     store.pendingRewards.isEmpty && companionExplanation == nil)
        .buttonStyle(V6FullAreaButtonStyle())
        .modifier(V6SoundLifecycle())
        .onChange(of:path) { old,new in
            if old != new { V6SoundEffects.shared.play(.page) }
        }
        .onChange(of:showsProfile) { _,_ in V6SoundEffects.shared.play(.open) }
        .onChange(of:showsLetter) { _,_ in V6SoundEffects.shared.play(.page) }
    }

    private var accountContent: some View {
        openingContent
        .overlay { rewardOverlay }
        .task(id: rewardGateKey) {
            guard let id = store.pendingRewards.first?.id, store.activeCareAnimationIDs.isEmpty else { return }
            guard presentedRewardID != id else { return }
            do { try await Task.sleep(for: .milliseconds(reduceMotion ? 100 : 450)) } catch { return }
            guard store.pendingRewards.first?.id == id, store.activeCareAnimationIDs.isEmpty else { return }
            withAnimation(V6Motion.reward(reduceMotion: reduceMotion)) { presentedRewardID = id }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: presentedRewardID)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: companionExplanation)
        .alert("账号服务", isPresented: Binding(get: { enteredMode == nil && cloud.error != nil }, set: { if !$0 { cloud.error = nil } })) {
            Button("知道了") { cloud.error = nil }
        } message: { Text(cloud.error ?? "") }
        .sheet(isPresented:$showsLegacyImportConsent) {
            V6LegacyGardenImportSheet()
        }
        .task(id:canPresentLegacyImport) {
            guard canPresentLegacyImport else { return }
            do {
                try store.markLegacyCloudImportOffered()
                showsLegacyImportConsent = true
            } catch { cloud.error = error.localizedDescription }
        }
        .onChange(of: store.signedInAccount) { _, account in
            if account == nil && enteredMode == .formal { returnToEntry() }
        }
        .onChange(of: cloud.session?.user.id) { old, new in
            if old != nil && new == nil { returnToEntry() }
        }
        .onChange(of: scenePhase) { _, phase in cloud.setActive(phase == .active && enteredMode == .formal) }
    }

    private var openingContent: some View {
        ZStack {
            if enteredMode == nil && isRestoringSavedSession && cloud.session != nil {
                V6ProfileStyle.paper.ignoresSafeArea()
                    .overlay { ProgressView().tint(V6ProfileStyle.teal) }
            } else if enteredMode == nil {
                V6EntryView(signedInAccount: cloud.session?.user.email, onFormal: { _ in connectCloudAccount() }, onDemo: { enter($0) })
                    .environment(\.v6CompanionCrownOverride, entryCompanionCrown)
                    .transition(V6Motion.pageTransition(forward: openingForward, reduceMotion: reduceMotion))
            } else if choosingOpeningCity {
                V6CityView(onContinue: finishOpeningCity, onBack: returnToEntry)
                    .v6BackSwipeSurface()
                    .transition(V6Motion.pageTransition(forward: openingForward, reduceMotion: reduceMotion))
            } else {
                NavigationStack(path: $path) {
                    gardenWithProfile
                        .navigationDestination(for: V6Route.self) { route in
                            destination(route)
                                .v6BackSwipeSurface(resetOn:route)
                                .environment(\.v6NavigationBack, {
                                    guard !path.isEmpty else { return }
                                    path.removeLast()
                                })
                        }
                }
                .transition(V6Motion.pageTransition(forward: openingForward, reduceMotion: reduceMotion))
            }
        }
    }

    private var rewardGateKey: String {
        "\(store.pendingRewards.first?.id.uuidString ?? "-")|\(store.activeCareAnimationIDs.isEmpty)"
    }

    @ViewBuilder private var rewardOverlay: some View {
        if enteredMode != nil && store.activeCareAnimationIDs.isEmpty {
            if let companionExplanation {
                V6CompanionExplanationView(message: companionExplanation, onDismiss: { self.companionExplanation = nil })
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(10)
            } else if let reward = store.pendingRewards.first, presentedRewardID == reward.id {
                V6RewardModal(receipt: reward, onCollect: {
                    guard store.pendingRewards.first?.id == reward.id else { return }
                    guard store.collectReward() else { return }
                    companionExplanation = reward.companionExplanation
                })
                    .onChange(of:reward.id,initial:true) { _,_ in V6SoundEffects.shared.play(.reward) }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(10)

            }
        }
    }

    private var canPresentLegacyImport: Bool {
        enteredMode == .formal && !choosingOpeningCity && openingTransitionFinished &&
        path.isEmpty && !showsProfile && !showsLetter && !showsLegacyImportConsent &&
        store.pendingRewards.isEmpty && companionExplanation == nil &&
        store.shouldOfferLegacyCloudImport
    }

    private var gardenWithProfile: some View {
        ZStack {
            V6GardenHomeView(
                onExplore: { path.append(.explore) },
                onBook: { path.append(.book) },
                onTwin: openTwinFromGarden,
                onTwinDetail: { id in
                    path.append(.twinDetail(id))
                },
                onProfile: { setProfileVisible(true) },
                onLetter: { setLetterVisible(true) },
                onOpenLetter: { path.append(.journeyLetter($0)) },
                onJournal: { archiveID, photoID in
                    if let archiveID, let photoID { path.append(.letterRecord(archiveID, photoID)) }
                    else { openMemoryTree(archiveID) }
                },
                isVisible: !showsProfile && !showsLetter && path.isEmpty
            )
            .id(store.gardenIdentity)
            .accessibilityHidden(showsProfile || showsLetter)
            .allowsHitTesting(!showsProfile && !showsLetter)

            GeometryReader { viewport in
                V6ProfileView(
                    isVisible: showsProfile,
                    onClose: { setProfileVisible(false) },
                    onExplore: { path.append(.explore) },
                    onBook: { path.append(.book) },
                    onBadges: { path.append(.badges) },
                    onMemoryTree: { openMemoryTree(nil) },
                    onArchive: { path.append(.archive(nil)) },
                    onFriends: { path.append(.friends) },
                    onAccount: { path.append(.account) }
                )
                .v6BackSwipeSurface(resetOn:showsProfile, revealsUnderlyingPage:true)
                .environment(\.v6BackSwipeVisible,showsProfile)
                .offset(x: reduceMotion ? 0 : (showsProfile ? profileDrag : -viewport.size.width))
                .opacity(reduceMotion && !showsProfile ? 0 : 1)
                .allowsHitTesting(showsProfile)
                .accessibilityHidden(!showsProfile)
                .simultaneousGesture(profileDismissGesture(width: viewport.size.width))
                .accessibilityAction(named: "返回花园") { setProfileVisible(false) }

            }
            .zIndex(1)
            if showsLetter {
                V6LetterEntryView(onClose: { setLetterVisible(false) }, preservesGarden: true, onLetter: { id in
                    setLetterVisible(false)
                    path.append(.journeyLetter(id))
                })
                .transition(.opacity)
                .zIndex(2)
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: V6Route) -> some View {
        switch route {
        case .explore:
            V6ExploreView(onClose: { if !path.isEmpty { path.removeLast() } },
                          onGarden: returnToGarden,
                          onArchive: { path.append(.archive($0)) },
                          onTwin: { path.append(.twinDetail($0)) })
        case .resumeDiscovery(let id):
            V6ExploreView(pendingPhotoID: id, onClose: { if !path.isEmpty { path.removeLast() } },
                          onGarden: returnToGarden,
                          onArchive: { path.append(.archive($0)) },
                          onTwin: { path.append(.twinDetail($0)) })
        case .book:
            V6BookView(onDetail: { path.append(.bookDetail($0)) }, onExplore: { path.append(.explore) })
        case .bookDetail(let kind):
            V6BookDetailView(kind: kind, onArchive: {
                let matches = store.ownedTwinArchives.filter { $0.species == kind.rawValue }
                if matches.count == 1, let id = matches.first?.id { path.append(.twinDetail(id)) }
                else { path.append(.speciesTwins(kind)) }
            })
        case .archive(let archiveID):
            V6PlantArchivePage(archiveID: archiveID,
                               onTwin: { path.append(.twinDetail($0)) },
                               onMemoryTree: { openMemoryTree($0) },
                               onRevisit: { path.append(.revisit($0, .free, nil)) },
                               onExplore: { path.append(.explore) },
                               onResume: { path.append(.resumeDiscovery($0)) })
        case .revisit(let archiveID, let intent, let letterID):
            V6RevisitView(archiveID: archiveID, intent: intent, letterID: letterID,
                          onArchive: { returnToMemoryTree($0) },
                          onExplore: { path.append(.explore) },
                          onExit: {
                              if !path.isEmpty { path.removeLast() }
                          })
        case .timeline(let archiveID):
            V6ObservationTimelineView(archiveID: archiveID, onGarden: returnToGarden,
                                      onMemoryTree: { returnToMemoryTree(archiveID) })
        case .letterRecord(let archiveID, let photoID):
            V6ObservationTimelineView(archiveID: archiveID, onGarden: returnToGarden,
                                      onMemoryTree: { returnToMemoryTree(archiveID) }, focusPhotoID: photoID)
        case .memoryTree(let requestedID):
            if let id = store.revisitableArchives.first(where: { requestedID == nil || $0.id == requestedID })?.id {
                V6MemoryTreePage(archiveID: id,
                                 onArchive: { returnToTwin(id) },
                                 onRevisit: {
                                     if store.isDemo || store.current.archives.first(where: { $0.id == id })?.isBoundToRealPlant == true {
                                         path.append(.revisit(id, .free, nil))
                                     } else { path.append(.explore) }
                                 },
                                 onTimeline: { path.append(.timeline(id)) })
            } else {
                V6TwinCollectionPage(onTwin: { path.append(.twinDetail($0)) },
                                     onExplore: { path.append(.explore) })
            }
        case .twin:
            V6TwinCollectionPage(onTwin: { path.append(.twinDetail($0)) },
                                 onExplore: { path.append(.explore) },
                                 onReference: { path.append(.stageReference($0)) })
        case .speciesTwins(let kind):
            V6TwinCollectionPage(onTwin: { path.append(.twinDetail($0)) },
                                 onExplore: { path.append(.explore) }, species: kind,
                                 onReference: { path.append(.stageReference($0)) })
        case .stageReference(let kind):
            V6StageReferencePage(species: kind)
        case .twinDetail(let id):
            V6TwinPage(archiveID: id,
                       onMemoryTree: { openMemoryTree(id) },
                       onGrowth: { path.append(.growth(id, nil)) },
                       onLetter: { path.append(.journeyLetter($0)) },
                       onRevisit: { path.append(.revisit(id, .free, nil)) })
        case .growth(let id, let letterID):
            V6GrowthTimelinePage(archiveID: id, letterID: letterID,
                                 onTwin: { returnToTwin(id) },
                                 onMemoryTree: { openMemoryTree(id) },
                                 onRevisit: { intent, letter in path.append(.revisit(id, intent, letter)) })
        case .journeyLetter(let letterID):
            if let letter = store.letters.first(where: { $0.id == letterID }) {
                V6JourneyLetterPage(letterID: letterID,
                                    onGrowth: { path.append(.growth(letter.archiveID, letterID)) },
                                    onRevisit: { intent, id in path.append(.revisit(letter.archiveID, intent, id)) },
                                    onRecord: {
                                        if let recordID = store.current.resolvedLetterRecords?[letterID] {
                                            path.append(.letterRecord(letter.archiveID, recordID))
                                        }
                                    })
            }
        case .badges:
            V6BadgeWallView()
        case .account:
            if store.mode == .formal {
                V6CloudSettingsView(onSignOut: { cloud.signOut(); returnToEntry() })
            } else {
            V6AccountView(onFriends: { path.append(.friends) },
                          onSignOut: { store.signOut(); returnToEntry() },
                          onCity: { path.append(.city) }, onCleared: returnToEntry)
            }
        case .city:
            V6CityView()
        case .friends:
            if store.mode.persistsProgress {
                VStack(spacing:16) {
                    V6PageHeader(title:"好友花园")
                    Text("好友与公开花园尚未开放").font(.headline)
                    Text("你的账号资料、花园和观察照片目前仅本人可访问。")
                        .foregroundStyle(.secondary).padding()
                    Spacer()
                }
            } else if store.isSignedInThisRun || store.isDemo || store.isCompetition {
                V6FriendsView(onGarden: { path.append(.friendGarden) },
                              onInvite: { path.append(.friendInvite) },
                              onSettings: { path.append(.publicGarden) })
            } else {
                V6FriendsGateView(onLogin: returnToEntry)
            }
        case .publicGarden:
            V6PublicGardenView(onPreview: { path.append(.publicPreview($0)) })
        case .publicPreview(let willOpen):
            V6PublicPreviewView(willOpen: willOpen, onConfirm: {
                store.setGardenPublic(willOpen)
                if willOpen {
                    path.append(.publicEnabled)
                } else if !path.isEmpty {
                    path.removeLast()
                }
            })
        case .publicEnabled:
            V6PublicEnabledView(onPreview: { path.append(.publicPreview(true)) },
                                onFriends: {
                                    if let index = path.lastIndex(of: .friends) {
                                        path.removeLast(path.count - index - 1)
                                    }
                                })
        case .friendInvite:
            V6FriendInviteView()
        case .friendGarden:
            V6FriendGardenView(onBack: { if !path.isEmpty { path.removeLast() } })
        case .letter:
            V6LetterEntryView(onLetter: { path.append(.journeyLetter($0)) })
        }
    }

    private func profileDismissGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 18, coordinateSpace: .global)
            .updating($profileDrag) { value, offset, transaction in
                guard showsProfile, !showsLetter,
                      abs(value.translation.width) > abs(value.translation.height) * 1.3 else { return }
                // No tween while touching: the page follows the finger directly.
                transaction.animation = nil
                offset = max(-width, min(0, value.translation.width))
            }
            .onEnded { value in
                guard showsProfile, !showsLetter else { return }
                let horizontal = abs(value.translation.width) > abs(value.translation.height) * 1.3
                let travelled = value.translation.width < -min(85, width * 0.25)
                let flicked = value.translation.width < -18 && value.predictedEndTranslation.width < -160
                if horizontal && (travelled || flicked) { setProfileVisible(false) }
            }
    }

    private func setProfileVisible(_ visible: Bool) {
        withAnimation(V6Motion.profile(reduceMotion: reduceMotion)) { showsProfile = visible }
    }

    private func returnToGarden() {
        showsProfile = false
        showsLetter = false
        path.removeAll()
    }

    private func connectCloudAccount(restoringSession: Bool = false) {
        Task { @MainActor in
            defer { isRestoringSavedSession = false }
            do {
                try await cloud.connect(store) {
                    if restoringSession && store.hasCloudCache { enter(.formal, animated: false) }
                }
                if enteredMode != .formal { enter(.formal, animated: !restoringSession) }
            }
            catch is CancellationError { }
            catch V6CloudError.expired { cloud.signOut(); cloud.error = V6CloudError.expired.localizedDescription }
            catch { cloud.error = error.localizedDescription }
        }
    }

    private var entryCompanionCrown: V6CompanionCrown {
        guard let user = cloud.session?.user, store.signedInAccount == user.email else { return .sprout }
        return V6CompanionCrown(rawValue: store.formal.crownID ?? "sprout") ?? .sprout
    }

    private func enter(_ mode: V6ExperienceMode, animated: Bool = true) {
        guard mode != .formal || store.isSignedInThisRun else { returnToEntry(); return }
        path = []
        showsProfile = false
        if mode != .formal { cloud.suspendGardenSynchronization() }
        store.switchMode(to: mode)
        if mode == .formal { cloud.setActive(scenePhase == .active) }
        openingForward = true
        openingTransitionFinished = false
        withAnimation(animated ? V6Motion.drawer(reduceMotion: reduceMotion) : nil,completionCriteria:.removed) {
            choosingOpeningCity = store.needsOpeningCity
            enteredMode = mode
        } completion: {
            openingTransitionFinished = true
        }
    }

    private func finishOpeningCity() {
        openingForward = true
        openingTransitionFinished = false
        withAnimation(V6Motion.drawer(reduceMotion: reduceMotion),completionCriteria:.removed) {
            choosingOpeningCity = false
        } completion: {
            openingTransitionFinished = true
        }
    }

    private func returnToEntry() {
        path = []
        showsProfile = false
        showsLetter = false
        companionExplanation = nil
        showsLegacyImportConsent = false
        openingTransitionFinished = false
        openingForward = false
        withAnimation(V6Motion.drawer(reduceMotion: reduceMotion)) {
            choosingOpeningCity = false
            enteredMode = nil
        }
    }

    private func setLetterVisible(_ visible: Bool) {
        withAnimation(reduceMotion ? .linear(duration: 0.15) : .easeInOut(duration: 0.25)) { showsLetter = visible }
    }

    private func openMemoryTree(_ requestedID: UUID?) {
        guard let id = store.revisitableArchives.first(where: { requestedID == nil || $0.id == requestedID })?.id else {
            path.append(.memoryTree(nil))
            return
        }
        path.append(.memoryTree(id))
    }

    private func returnToTwin(_ id: UUID) {
        if let index = path.lastIndex(of: .twinDetail(id)) {
            path.removeSubrange((index + 1)..<path.count)
        } else {
            path.removeAll { route in
                switch route {
                case .revisit, .journeyLetter, .growth, .memoryTree, .timeline, .letterRecord: true
                default: false
                }
            }
            path.append(.twinDetail(id))
        }
    }

    private func returnToMemoryTree(_ id: UUID) {
        if let index = path.lastIndex(of: .memoryTree(id)) {
            path.removeSubrange((index + 1)..<path.count)
        } else {
            returnToTwin(id)
            path.append(.memoryTree(id))
        }
    }

    private func openTwinFromGarden() {
        path.append(.twin)
    }

}

private struct V6CompanionExplanationView: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.36).ignoresSafeArea()
            V6AdaptiveModalContent {
                V6EnvironmentTaskPanel(text: message, actionTitle: "我知道啦", action: onDismiss, onDismiss: onDismiss)
                    .padding(.vertical, 20)
            }.scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment).frame(maxHeight: 520)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityAddTraits(.isModal)
    }
}

private struct V6RewardModal: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let receipt: V6RewardReceipt
    let onCollect: () -> Void
    private let ink = Color(red: 15 / 255, green: 61 / 255, blue: 75 / 255)
    private let mint = Color(red: 227 / 255, green: 244 / 255, blue: 239 / 255)

    var body: some View {
        ZStack {
            Color.black.opacity(0.48).ignoresSafeArea()
            V6AdaptiveModalContent {
                VStack(spacing: 12) {
                    if receipt.badgeIDs.isEmpty {
                        V6CurrentCompanion().frame(width: 70, height: 90)
                            .accessibilityHidden(true)
                    }
                    Text(receipt.title)
                        .font(.system(size: 27, weight: .bold))
                        .multilineTextAlignment(.center)
                    if receipt.lines.count == 1 {
                        Text(receipt.lines[0].title)
                            .font(.system(size: 17, weight: .bold))
                            .multilineTextAlignment(.center)
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(receipt.lines) { line in
                                Text("\(line.title)：\(summary(points: line.points, experience: line.experience))")
                            }
                        }
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 12) {
                        if receipt.points > 0 {
                            rewardTile(image: "V6RewardPointsIcon",
                                       title: "积分 +\(receipt.points)")
                        }
                        if receipt.experience > 0 {
                            rewardTile(image: "V6RewardExperienceIcon",
                                       title: "经验 +\(receipt.experience)")
                        }
                    }
                    .frame(maxWidth: .infinity)
                    ForEach(PlantQuestIntegrationModule.badgeCollectionItems(unlockedAtByID: store.displayedBadgeDates)
                        .filter { receipt.badgeIDs.contains($0.badgeID.rawValue) }, id: \.badgeID) { badge in
                        VStack(spacing: 4) {
                            ZStack {
                                Circle().fill(V6ProfileStyle.yellow.opacity(0.7)).frame(width: 156, height: 156)
                                BadgeFlipMedal(item: badge, reveal: true).scaleEffect(0.72).frame(width: 156, height: 156)
                            }
                            Text("获得徽章 · " + badge.displayName).font(.headline).multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    if let knowledge = receipt.knowledge {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("小知识").font(.caption.bold())
                            Text(knowledge).font(.system(size: 13)).lineSpacing(4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(Color(red: 0.89, green: 0.94, blue: 0.87), in: RoundedRectangle(cornerRadius: 15))
                    }
                    if let level = receipt.level {
                        Text("升至 Lv.\(level)" + (V6ProgressionPolicy.unlockDescription(for: level).map { " · \($0)" } ?? ""))
                            .font(.system(size: 13, weight: .semibold))
                            .multilineTextAlignment(.center)
                    }
                    Button(action: onCollect) {
                        Text("收下奖励")
                            .font(.system(size: 20, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .foregroundStyle(.white)
                            .background(Color(red: 237 / 255, green: 124 / 255, blue: 106 / 255),
                                        in: RoundedRectangle(cornerRadius: 18))
                            .contentShape(RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(V6FullAreaButtonStyle())
                    .padding(.top, 2)
                }
                .foregroundStyle(ink)
                .padding(20)
                .frame(maxWidth: 337)
                .background(Color(red: 1, green: 249 / 255, blue: 238 / 255),
                            in: RoundedRectangle(cornerRadius: 27))
                .overlay(RoundedRectangle(cornerRadius: 27).stroke(Color(red: 240 / 255, green: 231 / 255, blue: 214 / 255)))
                .shadow(color: .black.opacity(0.18), radius: 24, y: 9)
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .defaultScrollAnchor(.center, for: .alignment)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityAddTraits(.isModal)
    }

    private func rewardTile(image: String, title: String) -> some View {
        VStack(spacing: 5) {
            Image(image).resizable().scaledToFit().frame(width: 38, height: 38)
            Text(title).font(.system(size: 18, weight: .bold))
        }
        .frame(maxWidth: 142, minHeight: 92)
        .background(mint, in: RoundedRectangle(cornerRadius: 16))
    }

    private func summary(points: Int, experience: Int) -> String {
        [points > 0 ? "积分 +\(points)" : nil, experience > 0 ? "经验 +\(experience)" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
