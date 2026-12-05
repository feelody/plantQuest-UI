import SwiftUI

struct V6ObservationTimelineView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var showsReplay = false
    @State private var returnsToMemoryAfterReplay = false
    let archiveID: UUID
    let onGarden: () -> Void
    var onMemoryTree: (() -> Void)?
    var focusPhotoID: UUID?

    private var archive: V6PlantArchive? { store.current.archives.first { $0.id == archiveID } }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "\(archive?.plantName ?? "植物")观察日志", onBack: onMemoryTree)
            ScrollViewReader { proxy in ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("翻到\(archive?.plantName ?? "植物")的下一页").font(.system(size: 24, weight: .bold))
                    Text("\(archive?.isExample == true ? "示例照片" : "观察照片") · \(archive?.observationPhotos.count ?? 0) 次观察")
                        .font(.caption.bold()).padding(12).background(V6ProfileStyle.mint, in: Capsule())
                    if let archive {
                        ForEach(archive.initialStateHistory ?? [], id: \.id) { initial in
                            VStack(alignment: .leading, spacing: 12) {
                                Label("初始状态 · 已确认", systemImage: "checkmark.seal").font(.headline)
                                if let date = initial.confirmedAt {
                                    Text(date, format: .dateTime.year().month().day()).font(.caption).foregroundStyle(V6ProfileStyle.muted)
                                }
                                LabeledContent("昵称", value: initial.nickname)
                                LabeledContent("生长阶段", value: initialLabel(initial.growth.value))
                                LabeledContent("叶片状态", value: initialLabel(initial.leaf.value))
                                LabeledContent("花果状态", value: initialLabel(initial.reproductive.value))
                            }.font(.subheadline).padding(18).background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 20))
                        }
                        ForEach(Array(archive.observationPhotos.enumerated()), id: \.element.id) { index, photo in
                            HStack(alignment: .top, spacing: 16) {
                                VStack(spacing: 8) {
                                    Circle().fill(photo.isRevisit == true ? V6ProfileStyle.coral : .green)
                                        .frame(width: 20, height: 20)
                                    Rectangle().fill(V6ProfileStyle.line).frame(width: 2)
                                }.frame(width: 28)
                                VStack(alignment: .leading, spacing: 10) {
                                    V6ObservationImage(photo: photo).frame(height: 188).clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 20))
                                        .overlay(alignment: .topLeading) {
                                            Text("日志 \(String(format: "%02d", index + 1)) · \(label(photo))")
                                                .font(.caption.bold()).padding(9)
                                                .background(V6ProfileStyle.paper, in: Capsule()).padding(12)
                                        }
                                    Text(photo.capturedAt.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                                    if let organ = photo.observationOrgan ?? photo.markedPoint?.label { Text("观察部位 · \(organ)").font(.caption.bold()).foregroundStyle(V6ProfileStyle.teal) }
                                    if let change = photo.observedChange { Text(change).font(.subheadline.bold()) }
                                    if let note = photo.observationNote, !note.isEmpty {
                                        Text(note).font(.subheadline).foregroundStyle(V6ProfileStyle.muted)
                                    }
                                    if let knowledge = photo.learningNote {
                                        VStack(alignment: .leading, spacing: 8) {
                                            Text("伙伴的小知识").font(.caption.bold())
                                            Text(knowledge).font(.system(size: 14)).lineSpacing(4)
                                        }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                            .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 16))
                                    }
                                }
                            }.id(photo.id)
                        }
                    }
                }.padding(24)
            }.onAppear { if let focusPhotoID { proxy.scrollTo(focusPhotoID, anchor: .top) } } }
            if (archive?.observationPhotos.count ?? 0) < 2 {
                Text("再回访一次这株植物，就能对照两次观察。")
                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    .padding(.horizontal, 24)
            }
            V6PageButton(title: (archive?.observationPhotos.count ?? 0) == 1 ? "查看这张照片" : "播放照片回放") { showsReplay = true }
                .disabled(!V6PhotoReplayState.canOpen(count: archive?.observationPhotos.count ?? 0))
                .padding(.horizontal, 24).padding(.top, 16)
            if let onMemoryTree {
                Button(action: onMemoryTree) {
                    Text("回到手帐")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            Button(action: onGarden) {
                Text("回到花园")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
                    .contentShape(Rectangle())
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showsReplay, onDismiss: {
            if returnsToMemoryAfterReplay { returnsToMemoryAfterReplay = false; onMemoryTree?() }
        }) {
            V6PhotoReplayView(photos: archive?.observationPhotos ?? [], onMemoryTree: { returnsToMemoryAfterReplay = true; showsReplay = false }).environment(\.v6NavigationBack, nil)
        }
    }

    private func initialLabel(_ id: String?) -> String {
        guard let id else { return "暂不确定" }
        if id == "maturePlant" { return "成株" }
        if id == "notSeen" { return "未见花果" }
        return archive?.species.flatMap { V6ContentCatalog.shared.plant($0) }?.twinStages?.first { $0.id == id }?.label ?? "暂不确定"
    }

    private func label(_ photo: V6ObservationPhoto) -> String {
        photo.origin == .example && !store.isDemo ? "内置示例" : photo.isRevisit == true ? "回访" : "初见"
    }
}

struct V6PhotoReplayView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playback = V6PhotoReplayState()
    @Environment(\.scenePhase) private var scenePhase
    let photos: [V6ObservationPhoto]
    var onMemoryTree: (() -> Void)?

    var body: some View {
        VStack(spacing: 24) {
            V6PageHeader(title: photos.count == 1 ? "观察照片" : "照片回放")
            if !photos.isEmpty {
                TabView(selection: $playback.index) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { number, photo in
                        VStack(spacing: 16) {
                            V6ObservationImage(photo: photo).frame(maxHeight: .infinity).clipped()
                                .clipShape(RoundedRectangle(cornerRadius: 22))
                            Text(photo.capturedAt.formatted(date: .abbreviated, time: .omitted)).font(.headline)
                            Text(photo.origin == .example && !store.isDemo ? "内置示例照片" : photo.isRevisit == true ? "回访" : "初见")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                        }.padding(.horizontal, 24).padding(.bottom, 36).tag(number)
                    }
                }.tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: 24) {
                    Button { step(-1) } label: {
                        Image(systemName: "chevron.left").frame(width: 44, height: 44)
                    }.disabled(playback.index == 0).accessibilityLabel("上一张照片")
                    Text("第 \(playback.index + 1) 张 / 共 \(photos.count) 张").monospacedDigit()
                    if V6PhotoReplayState.canPlay(count: photos.count) {
                        Button { playback.toggle(count: photos.count) } label: {
                            Image(systemName: playback.playing ? "pause.fill" : "play.fill").frame(width: 44, height: 44)
                        }.accessibilityLabel(playback.playing ? "暂停回放" : "播放回放")
                    }
                    Button { step(1) } label: {
                        Image(systemName: "chevron.right").frame(width: 44, height: 44)
                    }.disabled(playback.index == photos.count - 1).accessibilityLabel("下一张照片")
                }.padding(.bottom, 24)
                if photos.count == 1 {
                    Text("这是第一次观察，回访后就能播放变化。")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted).padding(.horizontal, 24)
                }
            }
            if let onMemoryTree { Button(action: { onMemoryTree() }) {
                Text("去看记忆树  →")
                    .font(.headline)
                    .frame(minHeight: 44)
                    .padding(.bottom, 16)
                    .contentShape(Rectangle())
            } }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .buttonStyle(V6PressFeedbackStyle())
        .v6BackSwipeSurface()
        .onChange(of: scenePhase) { _, phase in if phase != .active { playback.playing = false } }
        .task(id: playback.playing) {
            guard playback.playing else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
                guard playback.playing else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { playback.advance(count: photos.count) }
                if !playback.playing { return }
            }
        }
    }

    private func step(_ amount: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
            playback.step(amount, count: photos.count)
        }
    }
}
