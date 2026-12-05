import SwiftUI

struct V6PlantArchivePage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let archiveID: UUID?
    let onTwin: (UUID) -> Void
    let onMemoryTree: (UUID) -> Void
    let onRevisit: (UUID) -> Void
    let onExplore: () -> Void
    var onResume: (UUID) -> Void = { _ in }
    @State private var selection: UUID?

    private var visibleArchives: [V6PlantArchive] {
        store.current.archives.filter { $0.isBoundToRealPlant || store.isDemo }
    }

    private var archive: V6PlantArchive? {
        visibleArchives.first { $0.id == (selection ?? archiveID) } ?? visibleArchives.first
    }

    var body: some View {
        Group {
            if let archive {
                archivePage(archive)
            } else {
                VStack(spacing: 0) {
                    V6PageHeader(title: "植物档案")
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("给第一次相遇留一页位置").font(.title2.bold())
                            Text("完成探索后，照片、位置和之后的回访都会留在这里。")
                                .foregroundStyle(V6ProfileStyle.muted)
                            pendingRecords
                        }.padding(24)
                    }
                    V6PageButton(title: "去拍照探索", action: onExplore).padding(24)
                }
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func archivePage(_ archive: V6PlantArchive) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                V6ArchivePhoto(photo: archive.photos.last)
                    .frame(width: geometry.size.width, height: geometry.size.height * 0.59 + 70)
                    .clipped().ignoresSafeArea(edges: .top)
                VStack(spacing: 0) {
                    V6PageHeader(title: "分身 · 现场照片", light: true)
                    HStack {
                        V6PlantLabel(text: archive.photos.last?.origin == .example && !store.isDemo ? "内置示例 · 第一次相遇" : "照片 · 相遇记录")
                        Spacer()
                    }.padding(.horizontal, 24).padding(.top, 46)
                    Spacer(minLength: 30)
                    VStack(alignment: .leading, spacing: 20) {
                        Capsule().fill(V6ProfileStyle.muted.opacity(0.4))
                            .frame(width: 50, height: 5).frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                        ScrollView {
                            VStack(alignment: .leading, spacing: 22) {
                                Text(archive.isBoundToRealPlant ? "已绑定实拍植株" : (store.isDemo ? "照片与观察记录" : "示例档案 · 等待实拍绑定"))
                                    .font(.caption.bold()).foregroundStyle(.green)
                                HStack {
                                    Text(archive.nickname).font(.title2.bold())
                                    Spacer()
                                    Image("V6HomeLeaf").resizable().scaledToFit().frame(width: 30, height: 30)
                                }
                                Rectangle().fill(V6ProfileStyle.line).frame(height: 1)
                                HStack(alignment: .top, spacing: 20) {
                                    Label("\(store.isDemo ? archive.photos.count : archive.photos.filter { $0.origin != .example }.count) 张照片",
                                          systemImage: "photo.on.rectangle")
                                    Spacer()
                                    Label(archive.locationHint ?? "位置待填写", systemImage: "mappin")
                                }.font(.subheadline.weight(.semibold))
                                if archiveID == nil, visibleArchives.count > 1 {
                                    Menu("选择植物档案") {
                                        ForEach(visibleArchives) { item in
                                            Button(item.nickname) { selection = item.id }
                                        }
                                    }.frame(minHeight: 44)
                                }
                                pendingRecords
                            }
                        }.scrollIndicators(.hidden)
                        if archive.species.flatMap(V6GardenObjectKind.init(rawValue:))?.canViewTwin == true {
                            V6PlantPrimaryButton(title: "打开这株植物的分身") { onTwin(archive.id) }
                        }
                        Button(action: { onMemoryTree(archive.id) }) {
                            Text("查看手帐（记忆树） →")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }
                    .padding(.horizontal, 24).padding(.top, 13).padding(.bottom, 8)
                    .frame(height: max(360, geometry.size.height * 0.50))
                    .background(V6ProfileStyle.paper, in: UnevenRoundedRectangle(topLeadingRadius: 29, topTrailingRadius: 29))
                }
            }
        }
    }

    @ViewBuilder private var pendingRecords: some View {
        if !store.current.pendingPhotos.isEmpty {
            Text("待确认发现 · \(store.current.pendingPhotos.count)").font(.headline)
            Text("照片已保存，确认植物后再记录物种和种子。")
                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
            ForEach(store.current.pendingPhotos) { photo in
                Button { onResume(photo.id) } label: {
                HStack(spacing: 12) {
                    V6ObservationImage(photo: photo).frame(width: 66, height: 66).clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 6) {
                        Text("等待确认").font(.subheadline.bold())
                        Text(photo.capturedAt, style: .date).font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }.padding(10).background(.white, in: RoundedRectangle(cornerRadius: 18))
                }.buttonStyle(V6FullAreaButtonStyle()).accessibilityLabel("继续确认这次发现")
            }
        }
    }
}

struct V6TwinCollectionPage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let onTwin: (UUID) -> Void
    let onExplore: () -> Void

    var species: V6GardenObjectKind?
    var onReference: ((V6GardenObjectKind) -> Void)?
    private var availableArchives: [V6PlantArchive] {
        store.ownedTwinArchives.filter { species == nil || $0.species == species?.rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "我的数字分身")
            ScrollView {
                LazyVStack(spacing: 20) {
                    if availableArchives.isEmpty && store.ownedTwinGardenKinds.filter({ species == nil || $0 == species }).isEmpty {
                        ContentUnavailableView("等待第一次相遇", systemImage: "leaf",
                                               description: Text("探索植物后，它的分身会出现在这里。"))
                        V6PlantPrimaryButton(title: "去探索", action: onExplore)
                    } else {
                        Text("每株植物都有自己的分身 · 只展示已获得的植物")
                            .font(.subheadline)
                            .foregroundStyle(V6ProfileStyle.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(Array(availableArchives.enumerated()), id: \.element.id) { item in
                        let archive = item.element
                        Button { onTwin(archive.id) } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                let access = store.twinStageAccess(archiveID:archive.id)
                                let stageIndex = archive.species.flatMap { V6ContentCatalog.shared.plant($0) }?.twinStages?.firstIndex { $0.id == access.currentStageID }
                                V6JourneyArtwork(archive:archive,stage:Double(stageIndex ?? 0),overview:stageIndex == nil)
                                    .frame(height: 230).frame(maxWidth: .infinity)
                                    .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 18))
                                HStack {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text("第 \(item.offset + 1) 株 · \(archive.nickname)").font(.headline)
                                        Text(access.basis)
                                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                }
                            }.padding(20).background(.white, in: RoundedRectangle(cornerRadius: 24))
                        }.buttonStyle(V6PressFeedbackStyle())
                    }
                    if let onReference {
                        ForEach(store.ownedTwinGardenKinds.filter { species == nil || $0 == species }) { kind in
                            let access = store.twinStageAccess(gardenKind:kind)
                            let stageIndex = kind.definition?.twinStages?.firstIndex { $0.id == access.currentStageID }
                            Button { onReference(kind) } label: {
                                VStack(alignment:.leading,spacing:12) {
                                    V6JourneyArtwork(archive:nil,stage:Double(stageIndex ?? 0),overview:stageIndex == nil,speciesID:kind.rawValue)
                                        .frame(height:230).frame(maxWidth:.infinity)
                                        .background(V6ProfileStyle.mint,in:RoundedRectangle(cornerRadius:18))
                                    HStack {
                                        VStack(alignment:.leading,spacing:6) {
                                            Text(kind.title).font(.headline)
                                            Text(access.basis).font(.caption).foregroundStyle(V6ProfileStyle.muted)
                                        }
                                        Spacer()
                                        Image(systemName:"arrow.up.right")
                                    }
                                }.padding(20).background(.white,in:RoundedRectangle(cornerRadius:24))
                            }.buttonStyle(V6PressFeedbackStyle())
                        }
                    }

                }.padding(24)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.mint.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct V6MemoryTreePage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let archiveID: UUID
    let onArchive: () -> Void
    let onRevisit: () -> Void
    let onTimeline: () -> Void
    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == archiveID } }
    private var visits: [V6ObservationPhoto] { archive?.observationPhotos ?? [] }
    private var realCount: Int { visits.count }
    private var plantName: String { archive?.recognition?.species.chineseName ?? (archive?.species == "ginkgo" ? "银杏" : "植物") }
    private let journalGreen = Color(red: 88 / 255, green: 143 / 255, blue: 92 / 255)
    private let coral = Color(red: 1, green: 107 / 255, blue: 80 / 255)

    var body: some View {
        GeometryReader { viewport in
            VStack(spacing: 0) {
                V6PageHeader(title: "\(plantName)手帐 · 记忆树", onBack: onArchive)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("分身 / 我的手帐 / 第 \(String(format: "%02d", max(realCount, 1))) 页")
                                .font(.system(size: 12, weight: .bold)).foregroundStyle(journalGreen)
                            Spacer()
                            Circle().fill(coral).frame(width: 14, height: 14)
                        }.padding(.horizontal, 6).padding(.bottom, 20)
                        journalCanvas
                            .aspectRatio(357.0 / 451.0, contentMode: .fit)
                        HStack {
                            Text("真实记录").font(.system(size: 13, weight: .bold)).foregroundStyle(journalGreen)
                            Spacer()
                            Text("\(realCount) 次").font(.system(size: 14, weight: .bold))
                        }.padding(.top, 24)
                        recordProgress.padding(.top, 10)
                        Text(realCount >= 3 ? "又见到了它，故事多一页" : "再见一次，故事又多一页").font(.system(size: 23, weight: .bold)).padding(.top, 18)
                        Text(realCount >= 3 ? "这次照片和你的发现，已经收进手帐。" : "回看照片和发现，带着新问题再去见它。")
                            .font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted).padding(.top, 12)
                        V6PlantPrimaryButton(title: "准备下一次复访", action: onRevisit).padding(.top, 22)
                    }.padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 24)
                }.scrollIndicators(.hidden)
            }
            .frame(width: viewport.size.width, height: viewport.size.height)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var journalCanvas: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / 357
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 24).fill(journalGreen.opacity(0.09)).offset(x: 5, y: 5)
                RoundedRectangle(cornerRadius: 24).fill(Color(red: 1, green: 254 / 255, blue: 249 / 255))
                    .overlay { RoundedRectangle(cornerRadius: 24).stroke(journalGreen.opacity(0.35), lineWidth: 1.5) }
                RoundedRectangle(cornerRadius: 2).fill(journalGreen)
                    .frame(width: 5, height: 84 * scale).offset(y: 29 * scale)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(plantName) · \(archive?.species == "ginkgo" ? "GINKGO" : "我的植物")")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(journalGreen)
                    Text(realCount >= 3 ? "\(realCount)次真实见面，新的发现也写进来了" : "\(realCount)次真实见面，正在长成回忆")
                        .font(.system(size: 11)).foregroundStyle(V6ProfileStyle.muted)
                }.offset(x: 20 * scale, y: 20 * scale)
                journalArt("V6JournalTreeGlow", width: 263, height: 264, x: 51, y: 79, scale: scale)
                journalArt("V6JournalSunGlow", width: 126, height: 126, x: 176, y: 91, scale: scale)
                journalArt("V6JournalVeinArc", width: 253, height: 139, x: 60, y: 93, scale: scale)
                journalArt("V6JournalPhotoThread", width: 393, height: 599, x: -18, y: -148, scale: scale)
                    .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
                    .clipped()
                Group {
                    if archive?.species == "ginkgo" {
                        Image("V6MemoryTree").resizable().scaledToFit()
                    } else {
                        V6JourneyArtwork(archive: archive, overview: true)
                    }
                }.frame(width: 254 * scale, height: 306 * scale)
                    .offset(x: 59 * scale, y: 77 * scale).accessibilityLabel("\(plantName)记忆树")
                if let first = visits.first {
                    photoCard(first, sequence: 1, scale: scale).rotationEffect(.degrees(6))
                        .offset(x: 11 * scale, y: 175 * scale)
                }
                if realCount > 1 {
                    photoCard(visits[1], sequence: 2, scale: scale).rotationEffect(.degrees(-6))
                        .offset(x: 242 * scale, y: 253 * scale)
                }
                if realCount >= 3, let latest = visits.last {
                    photoCard(latest, sequence: realCount, scale: scale)
                        .offset(x: 232 * scale, y: 66 * scale)
                } else {
                Button(action: onRevisit) {
                    VStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 25, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 37, height: 37).background(coral, in: Circle())
                        Text("下次见面").font(.system(size: 13, weight: .bold)).foregroundStyle(coral)
                        Text("补一张新照片").font(.system(size: 10)).foregroundStyle(V6ProfileStyle.muted)
                    }.frame(width: 103 * scale, height: 109 * scale)
                        .background(Color(red: 1, green: 239 / 255, blue: 232 / 255), in: RoundedRectangle(cornerRadius: 13))
                        .overlay { RoundedRectangle(cornerRadius: 13).stroke(coral, lineWidth: 1.5) }
                }.buttonStyle(V6PressFeedbackStyle()).offset(x: 241 * scale, y: 66 * scale)
                }
                journalArt("V6JournalDoodle", width: 65, height: 42, x: 27, y: 367, scale: scale)
                Text("轻点相片，重看那一天").font(.system(size: 11)).foregroundStyle(V6ProfileStyle.muted)
                    .frame(width: 216 * scale, alignment: .trailing).offset(x: 127 * scale, y: 407 * scale)
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .overlay(alignment: .leading) {
                Rectangle().fill(journalGreen).frame(width: 8).offset(x: -18)
                    .overlay {
                        VStack(spacing: 75 * scale) {
                            ForEach(0..<5) { _ in Circle().fill(journalGreen.opacity(0.65)).frame(width: 12, height: 12) }
                        }.offset(x: -18)
                    }
                    .allowsHitTesting(false)
            }
        }
    }

    private func journalArt(_ name: String, width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat, scale: CGFloat) -> some View {
        Image(name).resizable().scaledToFit().frame(width: width * scale, height: height * scale)
            .offset(x: x * scale, y: y * scale).accessibilityHidden(true).allowsHitTesting(false)
    }

    private var recordProgress: some View {
        GeometryReader { geometry in
            let progress = CGFloat(min(realCount, 3)) / 3
            ZStack(alignment: .leading) {
                Capsule().fill(V6ProfileStyle.mint).frame(height: 5)
                Capsule().fill(V6PageStyle.green).frame(width: geometry.size.width * progress, height: 5)
                ForEach(0..<3) { index in
                    Circle().fill(index < realCount ? V6PageStyle.green : V6ProfileStyle.paper)
                        .overlay { Circle().stroke(index < realCount ? .white : coral, lineWidth: 2) }
                        .frame(width: 17, height: 17)
                        .position(x: 8.5 + (geometry.size.width - 17) * CGFloat(index) / 2, y: 8.5)
                }
            }.frame(height: 17)
        }.frame(height: 17).accessibilityLabel("已记录 \(realCount) 次")
    }

    private func photoCard(_ photo: V6ObservationPhoto, sequence: Int, scale: CGFloat) -> some View {
        let displayedPhoto = archive?.detailPhoto(for: photo) ?? photo
        return Button(action: onTimeline) {
            VStack(spacing: 3) {
                V6ObservationImage(photo: displayedPhoto).frame(width: 95 * scale, height: 95 * scale).clipped()
                Text("\(String(format: "%02d", sequence)) \(sequence == 1 ? "初见" : "回访")")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(sequence == 1 ? V6ProfileStyle.ink : coral)
                Text(sequence == 1 ? "初次相遇" : "\(photo.capturedAt.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 9)).foregroundStyle(V6ProfileStyle.muted).lineLimit(1)
            }.padding(8 * scale).frame(width: 111 * scale, height: 141 * scale)
                .background(.white, in: RoundedRectangle(cornerRadius: 7))
                .overlay { RoundedRectangle(cornerRadius: 7).stroke(journalGreen.opacity(0.3), lineWidth: 1) }
                .shadow(color: journalGreen.opacity(0.12), radius: 0, x: 4, y: 6)
        }.buttonStyle(V6PressFeedbackStyle())
    }
}

private struct V6ArchivePhoto: View {
    let photo: V6ObservationPhoto?
    var body: some View {
        if let photo { V6ObservationImage(photo: photo) }
        else {
            Color(red: 0.15, green: 0.30, blue: 0.30)
                .overlay { Image(systemName: "photo").font(.largeTitle).foregroundStyle(.white.opacity(0.7)) }
                .accessibilityLabel("还没有照片")
        }
    }
}

private struct V6PlantLabel: View {
    let text: String
    var background: Color = .white
    var body: some View {
        Text(text).font(.caption.bold()).foregroundStyle(V6ProfileStyle.ink)
            .padding(.horizontal, 15).padding(.vertical, 8).background(background, in: Capsule())
    }
}

private struct V6PlantPrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title).font(.headline).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 58)
                .background(V6ProfileStyle.ink, in: RoundedRectangle(cornerRadius: 13))
        }.buttonStyle(V6PressFeedbackStyle())
    }
}
