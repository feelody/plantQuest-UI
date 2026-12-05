import PlantQuestContracts
import PlantQuestIntegration
import SwiftUI

private enum V6BadgeColors {
    static let canvas = Color(red: 1, green: 249 / 255, blue: 238 / 255)
    static let ink = Color(red: 33 / 255, green: 75 / 255, blue: 88 / 255)
    static let secondary = Color(red: 100 / 255, green: 124 / 255, blue: 128 / 255)
    static let board = Color(red: 248 / 255, green: 242 / 255, blue: 229 / 255)
    static let line = Color(red: 221 / 255, green: 231 / 255, blue: 222 / 255)
    static let mint = Color(red: 230 / 255, green: 244 / 255, blue: 236 / 255)
    static let gold = Color(red: 241 / 255, green: 223 / 255, blue: 158 / 255)
}

struct V6BadgeWallView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.v6NavigationBack) private var navigateBack
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Namespace private var badgeZoom
    @State private var isEditing = false
    @State private var draftWall: [V6BadgeWallPlacement] = []
    @State private var draggingWallBadgeID: String?
    @State private var wallDragOrigin: V6BadgeWallPlacement?
    @State private var wallFrame = CGRect.zero
    @State private var trayDrag: TrayDrag?

    private struct TrayDrag {
        let item: BadgeCollectionItemSnapshot
        let center: CGPoint
    }

    private var items: [BadgeCollectionItemSnapshot] {
        PlantQuestIntegrationModule.badgeCollectionItems(unlockedAtByID: store.displayedBadgeDates)
            .filter { $0.category == .album }
            .sorted { $0.badgeID < $1.badgeID }
    }

    private var earnedItems: [BadgeCollectionItemSnapshot] { items.filter(\.isUnlocked) }
    private var wall: [V6BadgeWallPlacement] {
        isEditing ? draftWall : store.displayedBadgeWall
    }

    var body: some View {
        Group {
            if isEditing {
                VStack(alignment: .leading, spacing: 0) {
                    wallHeader
                    if verticalSizeClass != .compact {
                        Text("拖动调整位置，轻点墙上徽章可移除")
                            .font(.system(size: 12))
                            .foregroundStyle(V6BadgeColors.secondary)
                            .padding(.horizontal, 24)
                            .padding(.top, 14)
                    }
                    editorTray.padding(.top, verticalSizeClass == .compact ? 6 : 16)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 500)
                .frame(maxWidth: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        wallHeader
                        collectionPreview.padding(.top, 18)
                    }
                    .frame(maxWidth: 500)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 32)
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let trayDrag {
                Image(trayDrag.item.artworkKey ?? "V6Badge01")
                    .resizable().scaledToFit()
                    .frame(width: 72, height: 72)
                    .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
                    .position(trayDrag.center)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .coordinateSpace(name: "v6-badge-editor")
        .onChange(of: isEditing) { _, _ in trayDrag = nil; clearWallDrag() }
        .background(V6BadgeColors.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("v6.badges.wall")
    }

    private var wallHeader: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Text(isEditing ? "把喜欢的徽章摆在这里" : "已获得 \(earnedItems.count) 枚 · 共 \(items.count) 枚")
                .font(.system(size: 13))
                .foregroundStyle(V6BadgeColors.secondary)
                .padding(.leading, 24)
                .padding(.top, 6)
            badgeWall
                .frame(height: isEditing && verticalSizeClass == .compact ? 150 : 244)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("v6-badge-editor")) } action: {
                    wallFrame = $0
                }
                .padding(.horizontal, 20)
                .padding(.top, 14)
        }
    }

    private var header: some View {
        V6PageHeader(title: isEditing ? "编辑徽章墙" : "徽章墙", onBack: {
            if isEditing { isEditing = false }
            else if let navigateBack { navigateBack() } else { dismiss() }
        }, prefersNativePop: !isEditing)
    }

    private var badgeWall: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 24)
                    .fill(V6BadgeColors.board)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24)
                            .stroke(V6BadgeColors.line, lineWidth: 1)
                    }
                HStack(spacing: 14) {
                    Text("我的展示").font(.system(size: 14, weight: .medium))
                    Text("\(wall.count) 枚")
                        .font(.system(size: 11))
                        .foregroundStyle(V6BadgeColors.secondary)
                    Spacer()
                    Button(action: {
                        if isEditing {
                            store.saveBadgeWall(draftWall)
                            isEditing = false
                        } else {
                            beginEditing()
                        }
                    }) {
                        Text(isEditing ? "完成" : "编辑").font(.system(size: 13, weight: .medium)).frame(width: 65, height: 36).background(isEditing ? V6BadgeColors.gold : V6BadgeColors.mint,
                                in: Capsule()).contentShape(Rectangle())
                    }
                }
                .foregroundStyle(V6BadgeColors.ink)
                .padding(.horizontal, 20)
                .padding(.top, 9)

                if wall.isEmpty {
                    Text(isEditing ? "从下方拖入喜欢的徽章" : "获得徽章后，可以放在这里展示")
                        .font(.footnote)
                        .foregroundStyle(V6BadgeColors.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                ForEach(Array(wall.enumerated()), id: \.element.id) { index, placement in
                    if let item = items.first(where: { $0.badgeID.rawValue == placement.badgeID }) {
                        wallBadge(item, index: index, in: geometry.size)
                            .position(x: geometry.size.width * placement.x,
                                      y: geometry.size.height * placement.y)
                            .zIndex(draggingWallBadgeID == placement.badgeID ? 1 : 0)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func wallBadge(_ item: BadgeCollectionItemSnapshot, index: Int, in wallSize: CGSize) -> some View {
        let art = V6BadgeWallArtwork(item: item, index: index)
        if isEditing {
            art
                .contentShape(Rectangle())
                .onTapGesture {
                    draftWall.removeAll { $0.badgeID == item.badgeID.rawValue }
                }
                .gesture(V6PlacementPan { value in
                    switch value.state {
                    case .began, .changed, .ended:
                        moveWallBadge(item.badgeID.rawValue, by: value.translation, in: wallSize)
                        if value.state == .ended { clearWallDrag() }
                    case .cancelled, .failed:
                        guard draggingWallBadgeID == item.badgeID.rawValue else { return }
                        if let origin = wallDragOrigin,
                           let index = draftWall.firstIndex(where: { $0.id == origin.id }) {
                            draftWall[index] = origin
                        }
                        clearWallDrag()
                    default: break
                    }
                })
                .accessibilityLabel("\(item.displayName)，拖动调整位置，轻点移除")
                .accessibilityAction(named: "移除") {
                    draftWall.removeAll { $0.badgeID == item.badgeID.rawValue }
                }
        } else {
            NavigationLink {
                V6BadgeDetailView(item: item) { beginEditing() }
                    .environment(\.v6NavigationBack, nil)
                    .navigationTransition(.zoom(sourceID: "wall-\(item.badgeID.rawValue)", in: badgeZoom))
            } label: {
                art.matchedTransitionSource(id: "wall-\(item.badgeID.rawValue)", in: badgeZoom)
            }
            .buttonStyle(V6FullAreaButtonStyle())
            .accessibilityLabel("查看\(item.displayName)")
        }
    }

    private var collectionPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("徽章收藏")
                    .font(.system(size: 18, weight: .medium))
                Spacer()
                NavigationLink {
                    V6BadgeAllCollectionView(items: items, isEditing: $isEditing) { beginEditing() }
                        .environment(\.v6NavigationBack, nil)
                } label: {
                    Text("全部 \(items.count) 枚 ›")
                        .font(.system(size: 13, weight: .medium))
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(V6BadgeColors.canvas, in: Capsule())
                }
            }
            .foregroundStyle(V6BadgeColors.ink)
            HStack {
                Text("已获得")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(V6BadgeColors.ink)
                    .frame(width: 76, height: 32)
                    .background(V6BadgeColors.mint, in: Capsule())
                Spacer()
                Text("轻点查看徽章")
                    .font(.system(size: 11))
                    .foregroundStyle(V6BadgeColors.secondary)
            }
            if earnedItems.isEmpty {
                Text("还没有获得徽章，继续探索花园吧")
                    .font(.footnote)
                    .foregroundStyle(V6BadgeColors.secondary)
                    .frame(maxWidth: .infinity, minHeight: 180)
            } else {
                badgeGrid(earnedItems)
                    .padding(.top, 6)
            }
        }
        .padding(.horizontal, 20)
    }

    private var editorTray: some View {
        VStack(alignment: .leading, spacing: 6) {
            if verticalSizeClass != .compact {
                HStack {
                    Text("挑选徽章")
                        .font(.system(size: 18, weight: .medium))
                    Spacer()
                    Text("\(earnedItems.count) 枚已获得")
                        .font(.system(size: 12))
                        .foregroundStyle(V6BadgeColors.secondary)
                }
                .padding(.horizontal, 20)
                Text("左右滑动挑选，向上拖到展示墙")
                    .font(.system(size: 12))
                    .foregroundStyle(V6BadgeColors.secondary)
                    .padding(.horizontal, 20)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 12) {
                    ForEach(earnedItems, id: \.badgeID) { item in
                        Button {
                            let slot = suggestedPlacement(for: item.badgeID.rawValue)
                            placeOnWall(item.badgeID.rawValue,
                                        at: CGPoint(x: slot.x * 353, y: slot.y * 244),
                                        in: CGSize(width: 353, height: 244))
                        } label: {
                            V6BadgeGridCell(item: item, selected: draftWall.contains { $0.badgeID == item.badgeID.rawValue })
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(V6FullAreaButtonStyle())
                        .gesture(V6PlacementPan(upwardOnly: true, coordinateSpace: "v6-badge-editor") {
                            updateTrayDrag(item, value: $0)
                        })
                        .opacity(trayDrag?.item.badgeID == item.badgeID ? 0.35 : 1)
                        .accessibilityHint("轻点加入展示墙，或向上拖动摆放")
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 103)
        }
        .foregroundStyle(V6BadgeColors.ink)
        .padding(.vertical, verticalSizeClass == .compact ? 4 : 12)
        .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24))
    }

    private func updateTrayDrag(_ item: BadgeCollectionItemSnapshot, value: V6PlacementPan.Value) {
        switch value.state {
        case .began:
            guard trayDrag == nil else { return }
            trayDrag = .init(item: item, center: value.location)
        case .changed, .ended:
            guard trayDrag?.item.badgeID == item.badgeID else { return }
            if value.state == .ended {
                if wallFrame.contains(value.location) {
                    let point = CGPoint(x: value.location.x - wallFrame.minX, y: value.location.y - wallFrame.minY)
                    placeOnWall(item.badgeID.rawValue, at: point, in: wallFrame.size)
                }
                trayDrag = nil
            } else {
                trayDrag = .init(item: item, center: value.location)
            }
        case .cancelled, .failed:
            if trayDrag?.item.badgeID == item.badgeID { trayDrag = nil }
        default: break
        }
    }

    private func badgeGrid(_ entries: [BadgeCollectionItemSnapshot]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4),
                  spacing: 6) {
            ForEach(entries, id: \.badgeID) { item in
                NavigationLink {
                    V6BadgeDetailView(item: item) { beginEditing() }
                    .environment(\.v6NavigationBack, nil)
                        .navigationTransition(.zoom(sourceID: item.badgeID, in: badgeZoom))
                } label: {
                    V6BadgeGridCell(item: item)
                        .matchedTransitionSource(id: item.badgeID, in: badgeZoom)
                }
                .buttonStyle(V6FullAreaButtonStyle())
            }
        }
    }

    private func beginEditing() {
        draftWall = store.displayedBadgeWall
        clearWallDrag()
        isEditing = true
    }

    private func clearWallDrag() {
        draggingWallBadgeID = nil
        wallDragOrigin = nil
    }

    private func moveWallBadge(_ id: String, by translation: CGSize, in size: CGSize) {
        guard size.width > 0, size.height > 0,
              let index = draftWall.firstIndex(where: { $0.badgeID == id }) else { return }
        if draggingWallBadgeID != id {
            draggingWallBadgeID = id
            wallDragOrigin = draftWall[index]
        }
        guard let origin = wallDragOrigin else { return }
        draftWall[index] = .init(badgeID: id,
                                 x: origin.x + translation.width / size.width,
                                 y: origin.y + translation.height / size.height)
    }

    private func placeOnWall(_ id: String, at point: CGPoint, in size: CGSize) {
        guard earnedItems.contains(where: { $0.badgeID.rawValue == id }),
              size.width > 0, size.height > 0 else { return }
        draftWall.removeAll { $0.badgeID == id }
        draftWall.append(.init(badgeID: id, x: point.x / size.width, y: point.y / size.height))
    }

    private func suggestedPlacement(for id: String) -> V6BadgeWallPlacement {
        if let existing = draftWall.first(where: { $0.badgeID == id }) { return existing }
        let columns = max(3, Int(ceil(sqrt(Double(draftWall.count + 1)))))
        let candidates = (0..<(columns * columns)).map { index in
            V6BadgeWallPlacement(badgeID: id,
                x: 0.12 + 0.76 * Double(index % columns) / Double(columns - 1),
                y: 0.25 + 0.55 * Double(index / columns) / Double(columns - 1))
        }
        func nearestDistance(_ point: V6BadgeWallPlacement) -> Double {
            draftWall.map { hypot(($0.x - point.x) * 353, ($0.y - point.y) * 244) }.min() ?? 0
        }
        return candidates.max { nearestDistance($0) < nearestDistance($1) }
            ?? .init(badgeID: id, x: 0.5, y: 0.5)
    }
}

private struct V6BadgeGridCell: View {
    let item: BadgeCollectionItemSnapshot
    var selected = false

    var body: some View {
        VStack(spacing: 5) {
            artwork
            Text(item.displayName)
                .font(.system(size: 10))
                .foregroundStyle(item.isUnlocked ? V6BadgeColors.ink : V6BadgeColors.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 76)
        }
        .frame(width: 76, height: 103, alignment: .top)
        .background(selected ? V6BadgeColors.mint : .clear,
                    in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.displayName)，\(item.isUnlocked ? "已获得" : "未获得")")
    }
    private var artwork: some View {
        Image(item.artworkKey ?? "V6Badge01")
            .resizable().scaledToFit().frame(width: 68, height: 68)
            .opacity(item.isUnlocked ? 1 : 0.27)
    }
}

private struct V6BadgeAllCollectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Namespace private var badgeZoom
    let items: [BadgeCollectionItemSnapshot]
    @Binding var isEditing: Bool
    let onPlace: () -> Void

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                V6PageHeader(title: "徽章收藏")
                Text("已获得 \(items.filter(\.isUnlocked).count) / \(items.count)")
                    .font(.system(size: 13))
                    .foregroundStyle(V6BadgeColors.secondary)
                    .padding(.leading, 24)
                    .padding(.top, 6)
                    .padding(.bottom, 18)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: 4),
                          spacing: 6) {
                    ForEach(items, id: \.badgeID) { item in
                        NavigationLink {
                            V6BadgeDetailView(item: item, onPlace: onPlace)
                                .navigationTransition(.zoom(sourceID: item.badgeID, in: badgeZoom))
                        } label: {
                            V6BadgeGridCell(item: item)
                                .matchedTransitionSource(id: item.badgeID, in: badgeZoom)
                        }
                        .buttonStyle(V6FullAreaButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
            }
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 30)
        }
        .background(V6BadgeColors.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("v6.badges.collection")
        .onChange(of: isEditing) { _, editing in
            guard editing else { return }
            Task { @MainActor in
                await Task.yield()
                dismiss()
            }
        }
    }
}

private struct V6BadgeDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let item: BadgeCollectionItemSnapshot
    let onPlace: () -> Void

    private var story: String {
        switch item.badgeID.rawValue {
        case "album-01": "第一位植物朋友，\n就这样走进了你的日常。"
        case "album-02": "你留心观察叶片的形状，\n发现了它独有的模样。"
        case "album-03": "你在花园种下第一颗种子，\n开始留心它的变化。"
        case "album-04": "你读了植物寄来的第一封信，\n知道它正在发生什么变化。"
        default: item.summary
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                V6PageHeader(title: "徽章详情")
                BadgeFlipMedal(item: item, reveal: false)
                    .scaleEffect(148.0 / 210.0)
                    .frame(height: 148)
                    .padding(.top, 55)

                Text(item.displayName)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(V6BadgeColors.ink)
                    .padding(.top, 21)
                Text(item.isUnlocked ? "已获得" : "未获得")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(V6BadgeColors.ink)
                    .frame(width: 76, height: 28)
                    .background(V6BadgeColors.mint, in: Capsule())
                    .padding(.top, 12)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color(red: 137 / 255, green: 183 / 255, blue: 159 / 255))
                            .frame(width: 3, height: 15)
                        Text("徽章说明").font(.system(size: 12, weight: .medium))
                            .foregroundStyle(V6BadgeColors.secondary)
                    }
                    Text(story).font(.system(size: 14)).lineSpacing(4)
                        .foregroundStyle(V6BadgeColors.ink)
                }
                .padding(20).frame(maxWidth: .infinity, minHeight: 107, alignment: .topLeading)
                .background(.white, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 20).padding(.top, 36)

                VStack(alignment: .leading, spacing: 8) {
                    Text("达成条件").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(V6BadgeColors.secondary)
                    Text(item.summary).font(.system(size: 14)).lineSpacing(4)
                        .foregroundStyle(V6BadgeColors.ink)
                    if !item.isUnlocked, item.availability == .active {
                        ProgressView(value: item.progress.rawValue).tint(V6BadgeColors.ink)
                    }
                }
                .padding(20).frame(maxWidth: .infinity, minHeight: 97, alignment: .topLeading)
                .background(V6BadgeColors.mint, in: RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 20).padding(.top, 12)

                if item.isUnlocked {
                    Button(action: {
                        onPlace()
                        dismiss()
                    }) {
                        Text("去摆放")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(V6BadgeColors.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(V6BadgeColors.gold, in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 40)
                }
            }
            .frame(maxWidth: 500)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 30)
        }
        .background(V6BadgeColors.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .accessibilityIdentifier("v6.badges.detail")
    }
}

/// Shared artwork sizing keeps the profile preview faithful to the editable wall.
private struct V6BadgeWallArtwork: View {
    let item: BadgeCollectionItemSnapshot
    let index: Int
    var scale: CGFloat = 1

    var body: some View {
        let sizes: [CGFloat] = [88, 80, 72, 86, 72, 72]
        let angles: [Double] = [-3, -7, 5, -4, -7, 4]
        Image(item.artworkKey ?? "V6Badge01")
            .resizable().scaledToFit()
            .frame(width: sizes[index % sizes.count] * scale,
                   height: sizes[index % sizes.count] * scale)
            .rotationEffect(.degrees(angles[index % angles.count]))
    }
}

struct V6BadgeWallPreview: View {
    let placements: [V6BadgeWallPlacement]
    let items: [BadgeCollectionItemSnapshot]

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / 353
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 24 * scale)
                    .fill(V6BadgeColors.board)
                    .overlay {
                        RoundedRectangle(cornerRadius: 24 * scale).stroke(V6BadgeColors.line)
                    }
                HStack(spacing: 10) {
                    Text("我的展示").font(.caption.weight(.medium))
                    Text("\(placements.count) 枚").font(.caption2).foregroundStyle(V6BadgeColors.secondary)
                }
                .foregroundStyle(V6BadgeColors.ink)
                .padding(.horizontal, 20 * scale).padding(.top, 15 * scale)
                if placements.isEmpty {
                    Text("把喜欢的徽章摆上墙吧")
                        .font(.caption).foregroundStyle(V6BadgeColors.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                ForEach(Array(placements.enumerated()), id: \.element.id) { index, placement in
                    if let item = items.first(where: { $0.badgeID.rawValue == placement.badgeID && $0.isUnlocked }) {
                        V6BadgeWallArtwork(item: item, index: index, scale: scale)
                            .position(x: geometry.size.width * placement.x,
                                      y: geometry.size.height * placement.y)
                    }
                }
            }
        }
        .aspectRatio(353.0 / 244.0, contentMode: .fit)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
