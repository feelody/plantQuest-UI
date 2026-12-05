import SwiftUI

private enum ShopGuideStep: Hashable { case welcome, category, product, exchange }

private struct ShopGuideAnchorKey: PreferenceKey {
    static var defaultValue: [ShopGuideStep: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [ShopGuideStep: Anchor<CGRect>], nextValue: () -> [ShopGuideStep: Anchor<CGRect>]) {
        value.merge(nextValue(), uniquingKeysWith: { first, _ in first })
    }
}

/// Page 2: 686:9013 / 686:9371 / 743:10520. The rack is the original
/// transparent Figma artwork; shelf coordinates are relative to its 367×370 slot.
struct V6BirdShopView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @EnvironmentObject private var cloud: V6CloudAccount
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onClose: () -> Void
    var onPlaceFurniture: ((V6GardenObjectKind) -> Void)? = nil
    var opensFurniture = false
    var focusedKind: V6GardenObjectKind? = nil
    var onExplore: (() -> Void)? = nil

    @State private var category: V6BirdShopCategory = .seeds
    @State private var page = 0
    @State private var selectedKind: V6GardenObjectKind = .ginkgo
    @State private var receipt: String?
    @State private var pendingExchange: V6BirdShopProduct?
    @State private var exchangedProduct: V6BirdShopProduct?
    @State private var didExchange = false
    @State private var justCompletedShopGuide = false
    @State private var confirmingExchange = false
    @State private var guideStep: ShopGuideStep?
    @State private var welcomeFurniture: [V6GardenObjectKind] = []
    @AccessibilityFocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .title2) private var titleSize = 23.0

    private let ink = Color(red: 18 / 255, green: 61 / 255, blue: 71 / 255)
    private let teal = Color(red: 8 / 255, green: 89 / 255, blue: 97 / 255)
    private let paper = Color(red: 1, green: 251 / 255, blue: 240 / 255)
    private let mint = Color(red: 222 / 255, green: 245 / 255, blue: 240 / 255)
    private let border = Color(red: 141 / 255, green: 186 / 255, blue: 177 / 255)
    private let selectedTag = Color(red: 0, green: 101 / 255, blue: 109 / 255)
    private let tagPaper = Color(red: 1, green: 249 / 255, blue: 237 / 255)
    private let tagBorder = Color(red: 159 / 255, green: 207 / 255, blue: 201 / 255)
    private let coral = Color(red: 1, green: 107 / 255, blue: 85 / 255)

    private var pages: [[V6BirdShopProduct]] {
        category.pages(for: store.mode, catalog: store.content, seedIsUnlocked: store.isShopItemUnlocked)
    }
    private var currentPage: Int { min(page, max(0, pages.count - 1)) }
    private var products: [V6BirdShopProduct] {
        let pages = pages
        return pages.isEmpty ? [] : pages[min(page, pages.count - 1)]
    }
    private var selection: V6BirdShopProduct? {
        if guideStep == .category || guideStep == .product { return nil }
        return products.first { $0.kind == selectedKind && store.isShopItemUnlocked($0.kind) }
            ?? products.first { store.isShopItemUnlocked($0.kind) }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, 500)
            let scale = width / 393
            ZStack(alignment: .bottom) {
                paper.opacity(0.30)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onClose)
                    .allowsHitTesting(pendingExchange == nil && exchangedProduct == nil)
                    .accessibilityHidden(true)

                VStack(spacing: 0) {
                    shopkeeper(scale: scale)
                        .frame(height: 50 * scale)
                        .zIndex(1)

                    ScrollViewReader { reader in
                    ScrollView {
                        VStack(spacing: 0) {
                            header
                                .padding(.horizontal, 24 * scale)
                                .padding(.top, 16 * scale)
                            categories
                                .padding(.horizontal, 24 * scale)
                                .padding(.top, 24 * scale)

                            if products.isEmpty {
                                unavailableProducts.padding(24)
                            } else {
                                if dynamicTypeSize.isAccessibilitySize {
                                    accessibleProducts.padding(24)
                                } else {
                                    shelf(scale: scale).padding(.top, -2 * scale)
                                    pagination
                                        .frame(width: 185 * scale, height: 44)
                                        .frame(maxWidth: .infinity)
                                }
                                selectedProductCard
                                    .id("shop-exchange")
                                    .padding(.horizontal, 24 * scale)
                                    .padding(.top, 7 * scale)
                                    .padding(.bottom, max(26 * scale, geometry.safeAreaInsets.bottom))
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .frame(maxHeight: min(651 * scale, geometry.size.height - 120))
                    .background(paper, in: UnevenRoundedRectangle(
                        topLeadingRadius: 28, topTrailingRadius: 28))
                    .overlay(alignment: .top) {
                        UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
                            .stroke(border.opacity(0.4))
                            .allowsHitTesting(false)
                    }
                    .onChange(of: guideStep) { _, step in
                        if step == .exchange {
                            withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) {
                                reader.scrollTo("shop-exchange", anchor: .bottom)
                            }
                        }
                    }
                    }
                }
                .frame(width: width)
                .accessibilityHidden(pendingExchange != nil || exchangedProduct != nil || guideStep == .welcome || activeShopGuide != nil)
                .allowsHitTesting(pendingExchange == nil && exchangedProduct == nil && guideStep != .welcome)

                if guideStep == .welcome {
                    V6FurnitureUnlockCard(kinds: welcomeFurniture,
                        title: welcomeFurniture.isEmpty ? "欢迎来到小鸟商店" : "第一批家具可以兑换了",
                        detail: "探索植物能获得积分。在这里挑选种子和家具，确认兑换后，物品会放进背包。先来认识家具货架吧！",
                        actionTitle: "下一步：认识家具货架", onContinue: {
                            guard store.acknowledgeFurnitureUnlocks(welcomeFurniture) else { return }
                            guideStep = .category
                        }, onLater: onClose)
                    .transition(.opacity).zIndex(4)
                }

                if let product = pendingExchange {
                    Color.black.opacity(0.34)
                        .ignoresSafeArea()
                        .onTapGesture { pendingExchange = nil }
                        .accessibilityHidden(true)
                    exchangeConfirmation(for: product)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                        .zIndex(2)
                }
                if let product = exchangedProduct {
                    Color.black.opacity(0.34).ignoresSafeArea().accessibilityHidden(true)
                    exchangeSuccess(for: product)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
                        .zIndex(3)
                }
            }
            .overlayPreferenceValue(ShopGuideAnchorKey.self) { anchors in
                GeometryReader { viewport in
                    if let step = activeShopGuide, let anchor = anchors[step] {
                        shopSpotlight(step, frame: viewport[anchor], viewport: viewport.size)
                    }
                }
            }
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.2),
                       value: pendingExchange?.id)
            .animation(reduceMotion ? .easeOut(duration: 0.15) : .easeOut(duration: 0.2),
                       value: exchangedProduct?.id)
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .onAppear {
            titleFocused = true
            category = opensFurniture ? .decor : .seeds
            if let focusedKind {
                category = focusedKind.isPlant ? .seeds : .decor
                page = pages
                    .firstIndex(where: { $0.contains(where: { $0.kind == focusedKind }) }) ?? 0
                selectedKind = focusedKind
                if store.needsBirdShopGuide { guideStep = .exchange }
            } else if store.needsBirdShopGuide {
                welcomeFurniture = store.unseenFurnitureUnlocks
                guideStep = .welcome
            }
        }
        .animation(V6Motion.controls(reduceMotion: reduceMotion), value: guideStep)
        .sensoryFeedback(.success, trigger: didExchange)
    }

    private func shopkeeper(scale: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: -9 * scale) {
            Spacer(minLength: 0)
            Text("啾，挑件喜欢的吧！")
                .font(.caption.weight(.bold))
                .foregroundStyle(teal)
                .frame(width: 175 * scale, alignment: .leading)
                .frame(minHeight: 34 * scale)
                .padding(.leading, 12 * scale)
                .background(mint, in: RoundedRectangle(cornerRadius: 14))
                .overlay { RoundedRectangle(cornerRadius: 14).stroke(border) }
                .padding(.bottom, 4 * scale)
            Button { V6SoundEffects.shared.play(.bird) } label: {
                Image("GardenFurnitureBirdMessenger")
                    .resizable().scaledToFit()
                    .frame(width: 91 * scale, height: 65 * scale)
                    .contentShape(Rectangle())
            }
            .buttonStyle(V6PressFeedbackStyle())
            .offset(y: 15 * scale)
            .accessibilityLabel("小鸟")
        }
        .padding(.trailing, 19 * scale)
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("小鸟商店")
                .font(.system(size: titleSize, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($titleFocused)
            Spacer(minLength: 8)
            Text("★ \(store.pointsDescription)")
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(teal)
                .padding(.horizontal, 13)
                .frame(minHeight: 31)
                .background(mint, in: Capsule())
                .padding(.trailing, 15)
                .accessibilityLabel(store.hasUnlimitedPoints ? "比赛模式积分不限" : "剩余积分 \(store.current.points)")
        }
        .foregroundStyle(ink)
        .frame(minHeight: 44)
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(teal)
                    .frame(width: 28, height: 28)
                    .background(mint, in: Circle())
                    .overlay { Circle().stroke(border.opacity(0.7)) }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(V6PressFeedbackStyle())
            .offset(x: 9, y: -15)
            .accessibilityLabel("收起小鸟商店")
        }
    }

    private var categories: some View {
        HStack(spacing: 8) {
            ForEach(V6BirdShopCategory.allCases) { item in
                Button {
                    category = item
                    page = 0
                    selectedKind = products.first?.kind ?? .ginkgo
                    receipt = nil
                    if item == .decor, guideStep == .category { guideStep = .product }
                    else if item == .seeds, guideStep == .product || guideStep == .exchange { guideStep = .category }
                } label: {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(category == item ? .white : teal)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(category == item ? teal : mint, in: Capsule())
                        .overlay {
                            if guideStep == .category && item == .decor {
                                Capsule().stroke(V6ProfileStyle.yellow, lineWidth: 3)
                            }
                        }
                }
                .buttonStyle(V6PressFeedbackStyle())
                .accessibilityAddTraits(category == item ? .isSelected : [])
                .anchorPreference(key: ShopGuideAnchorKey.self, value: .bounds) { item == .decor ? [.category: $0] : [:] }
            }
        }
    }

    private func shelf(scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            // Page 2 places the halo behind the rack, with the artwork in front.
            if let product = selection,
               let index = products.firstIndex(where: { $0.kind == product.kind }) {
                let bottom: CGFloat = index >= 2 ? 299 : 172
                Image(product.glowImageName)
                    .resizable()
                    .frame(width: product.glowSize.width * scale,
                           height: product.glowSize.height * scale)
                    .position(x: CGFloat(index % 2 == 1 ? 251 : 111) * scale,
                              y: (bottom - product.artworkSize.height / 2
                                  - (product.kind.isPlant ? 7 : 4)) * scale)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            Image("BirdShopShelf")
                .resizable().scaledToFit()
                .frame(width: 367 * scale, height: 370 * scale)
                .allowsHitTesting(false)
                .accessibilityHidden(true)

            ForEach(Array(products.enumerated()), id: \.element.kind) { index, product in
                let unlocked = store.isShopItemUnlocked(product.kind)
                productSlot(product, unlocked: unlocked, lowerShelf: index >= 2, scale: scale)
                    .position(x: CGFloat(index % 2 == 1 ? 251 : 111) * scale,
                              y: CGFloat(index >= 2 ? 272.5 : 144.5) * scale)
            }

            if products.count < 4 {
                let spansShelf = category == .seeds && products.count <= 2
                nextDiscovery
                    .frame(width: CGFloat(spansShelf ? 251 : 111) * scale, height: 69 * scale)
                    .position(x: CGFloat(spansShelf ? 181.5 : 251.5) * scale, y: 248.5 * scale)
            }

        }
        .frame(width: 367 * scale, height: 350 * scale, alignment: .top)
    }

    private func productSlot(_ product: V6BirdShopProduct, unlocked: Bool,
                             lowerShelf: Bool, scale: CGFloat, displayHalo: Bool = false) -> some View {
        let height: CGFloat = lowerShelf ? 123 : 129
        let artworkBottom: CGFloat = lowerShelf ? 88 : 92
        let tagY: CGFloat = lowerShelf ? 111 : 116
        return Button {
            selectedKind = product.kind
            receipt = nil
            if category == .decor, guideStep == .product { guideStep = .exchange }
        } label: {
            ZStack(alignment: .topLeading) {
                if unlocked {
                    if displayHalo && selection?.kind == product.kind {
                        Image(product.glowImageName).resizable()
                            .frame(width: product.glowSize.width * scale,
                                   height: product.glowSize.height * scale)
                            .position(x: 58 * scale,
                                      y: (artworkBottom - product.artworkSize.height / 2
                                          - (product.kind.isPlant ? 7 : 4)) * scale)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                    Ellipse().fill(ink.opacity(0.16))
                        .frame(width: min(62, product.artworkSize.width * 0.7) * scale,
                               height: 3 * scale)
                        .position(x: 58 * scale, y: (artworkBottom - 0.5) * scale)
                    V6BirdShopArtwork(product: product)
                        .frame(width: product.artworkSize.width * scale,
                               height: product.artworkSize.height * scale)
                        .position(x: 58 * scale,
                                  y: (artworkBottom - product.artworkSize.height / 2) * scale)
                    priceTag(product, scale: scale)
                        .frame(width: 96 * scale, height: 24 * scale)
                        .position(x: 58 * scale, y: tagY * scale)
                } else {
                    VStack(spacing: 0) {
                        Text("?").font(.title.weight(.bold))
                        Text(product.kind.isPlant ? "下次发现" : "Lv.\(V6ProgressionPolicy.requiredLevel(for: product.kind)) 解锁").font(.caption2)
                    }
                    .foregroundStyle(teal)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: 116 * scale, height: height * scale)
            .contentShape(Rectangle())
        }
        .buttonStyle(V6PressFeedbackStyle())
        .disabled(!unlocked)
        .accessibilityLabel(unlocked ? ("\(product.title)，\(product.cost)积分") : product.kind.isPlant ? "待发现的植物" : "\(product.title)，Lv.\(V6ProgressionPolicy.requiredLevel(for: product.kind)) 解锁")
        .accessibilityAddTraits(selection?.kind == product.kind ? .isSelected : [])
        .anchorPreference(key: ShopGuideAnchorKey.self, value: .bounds) {
            category == .decor && product.kind == guideProduct?.kind ? [.product: $0] : [:]
        }
    }

    private func priceTag(_ product: V6BirdShopProduct, scale: CGFloat) -> some View {
        let selected = selection?.kind == product.kind
        return HStack(spacing: 3 * scale) {
            if selected {
                Image("BirdShopCheck")
                    .resizable().scaledToFit()
                    .frame(width: 12 * scale, height: 12 * scale)
            }
            Text("\(product.shortTitle) \(product.cost)★")
                .font(.system(size: 11 * scale, weight: .bold))
                .lineLimit(1)
        }
        .foregroundStyle(selected ? tagPaper : ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(selected ? selectedTag : tagPaper, in: Capsule())
        .overlay {
            if !selected { Capsule().stroke(tagBorder, lineWidth: 0.7 * scale) }
        }
        .accessibilityHidden(true)
    }

    private var nextDiscovery: some View {
        VStack(spacing: 0) {
            if category == .seeds { Text("?").font(.title.weight(.bold)) }
            Text(category == .seeds ? "下次发现" : "待上架")
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(teal.opacity(0.8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(mint.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(border) }
        .accessibilityElement(children: .combine)
    }

    private var pagination: some View {
        HStack(spacing: 6) {
            pageButton(forward: false)
            Text("\(currentPage + 1) / \(pages.count)")
                .font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(ink.opacity(0.75))
                .frame(maxWidth: .infinity)
                .accessibilityLabel("第 \(currentPage + 1) 页，共 \(pages.count) 页")
            pageButton(forward: true)
        }
    }

    private func pageButton(forward: Bool) -> some View {
        let available = forward ? currentPage + 1 < pages.count : currentPage > 0
        return Button {
            let next = currentPage + (forward ? 1 : -1)
            guard pages.indices.contains(next) else { return }
            page = next
            selectedKind = products.first?.kind ?? .ginkgo
            receipt = nil
        } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(available ? (forward ? .white : teal) : border)
                .frame(width: 28, height: 28)
                .background(available ? (forward ? coral : mint) : mint.opacity(0.5), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(V6PressFeedbackStyle())
        .disabled(!available)
        .accessibilityLabel(forward ? "下一页商品" : "上一页商品")
        .accessibilityIdentifier(forward ? "bird-shop-next-page" : "bird-shop-previous-page")
    }

    private var selectedProductCard: some View {
        HStack(alignment: .top, spacing: 10) {
            if let product = selection {
                V6BirdShopArtwork(product: product)
                    .frame(width: 55, height: 54)
                    .frame(width: 61, height: 61)
                    .background(mint.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
                    .overlay { RoundedRectangle(cornerRadius: 14).stroke(border.opacity(0.7)) }
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 3) {
                    Text("已解锁")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color(red: 86 / 255, green: 165 / 255, blue: 107 / 255))
                    Text(product.title).font(.headline).foregroundStyle(ink)
                    Text(product.description)
                        .font(.caption2).foregroundStyle(ink.opacity(0.75))
                    Button {
                        pendingExchange = product
                    } label: {
                        Text("\(product.cost)★ 兑换 · 放入\(product.kind.isPlant ? "种子" : "家具")背包")
                            .font(.caption.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(V6PressFeedbackStyle())
                    .foregroundStyle(.white)
                    .background(store.canAfford(product.kind) ? coral : ink.opacity(0.4), in: Capsule())
                    .disabled(!store.canAfford(product.kind))
                    .anchorPreference(key: ShopGuideAnchorKey.self, value: .bounds) { [.exchange: $0] }
                    .padding(.top, 4)
                    if let receipt {
                        Text(receipt).font(.caption2).foregroundStyle(teal)
                            .accessibilityAddTraits(.updatesFrequently)
                    } else if !store.canAfford(product.kind) {
                        Text("还差 \(max(0, product.cost - store.current.points)) 积分。拍照发现植物、完成回访或照料，都能获得积分。")
                            .font(.caption2).foregroundStyle(ink.opacity(0.75))
                        if let onExplore {
                            Button("去探索，积攒积分", action: onExplore).font(.subheadline.bold()).frame(minHeight: 44)
                                .buttonStyle(V6PressFeedbackStyle())
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text(guideStep == .category ? "先认识家具货架" : guideStep == .product ? "轻点货架上的一件家具" : "先去发现一株植物").font(.headline)
                    Text(guideStep == .category ? "轻点上方「家具」，继续下一步。" : guideStep == .product ? "选择后，会在这里显示价格和占地大小。" : "真实识别后，种子会出现在这里。")
                        .font(.subheadline).foregroundStyle(ink.opacity(0.75))
                }
                .frame(maxWidth: .infinity, minHeight: 95, alignment: .leading)
            }
        }
        .padding(.leading, 16).padding(.trailing, 13).padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
        .background(paper, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).stroke(border.opacity(0.8)) }
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3).fill(coral).frame(width: 7)
        }
    }

    private func exchangeConfirmation(for product: V6BirdShopProduct) -> some View {
        VStack(spacing: 16) {
            Text("确认兑换")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(ink)
                .accessibilityAddTraits(.isHeader)

            V6BirdShopArtwork(product: product)
                .frame(width: 138, height: 138)
                .frame(maxWidth: .infinity)
                .frame(height: 158)
                .background(mint.opacity(0.7), in: RoundedRectangle(cornerRadius: 22))

            Text(product.title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(ink)
            Text("确认使用 \(product.cost) 积分兑换 \(product.title)？")
                .font(.subheadline)
                .foregroundStyle(ink.opacity(0.8))
                .multilineTextAlignment(.center)

            if let receipt {
                Text(receipt).font(.caption).foregroundStyle(ink)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Button { confirmExchange(product) } label: {
                HStack {
                    if confirmingExchange { ProgressView().tint(.white) }
                    Text(confirmingExchange ? "正在确认兑换…" : "确认兑换 · \(product.cost) 积分")
                }
                .font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(V6PressFeedbackStyle())
            .foregroundStyle(.white)
            .background(coral, in: RoundedRectangle(cornerRadius: 16))
            .disabled(confirmingExchange || !store.canAfford(product.kind))

            Button(action: { pendingExchange = nil }) {
                Text(confirmingExchange ? "稍后查看结果" : "取消")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .background(paper, in: RoundedRectangle(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).stroke(border.opacity(0.8)) }
        .padding(.horizontal, 24)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { pendingExchange = nil }
    }

    private func confirmExchange(_ product: V6BirdShopProduct) {
        guard !confirmingExchange else { return }
        confirmingExchange = true
        Task { @MainActor in
            defer { confirmingExchange = false }
            do {
                // The purchase and inventory update commit locally with the
                // outbox. Background sync confirms it without blocking the bag.
                let completesGuide = store.needsBirdShopGuide && !product.kind.isPlant
                try store.buy(product.kind)
                justCompletedShopGuide = completesGuide
                pendingExchange = nil
                receipt = nil
                store.feedback = nil
                exchangedProduct = product
                if !product.kind.isPlant { guideStep = nil }
                didExchange.toggle()
                V6SoundEffects.shared.play(.success)
            } catch {
                receipt = error.localizedDescription
                V6SoundEffects.shared.play(.notice)
            }
        }
    }

    @ViewBuilder private func exchangeSuccess(for product: V6BirdShopProduct) -> some View {
        if justCompletedShopGuide {
            guideCompletion(for: product)
        } else {
            VStack(spacing: 18) {
                Text("已放入背包").font(.system(size: 23, weight: .bold)).accessibilityAddTraits(.isHeader)
                V6BirdShopArtwork(product: product)
                    .frame(width: 138, height: 138)
                    .frame(maxWidth: .infinity).frame(height: 158)
                    .background(mint, in: RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
                    .modifier(V6ShopRewardReveal())
                Text("获得\(product.title) ×1").font(.system(size: 21, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("已放进你的\(product.kind.isPlant ? "种子" : "家具")背包")
                    .font(.subheadline).foregroundStyle(ink.opacity(0.8))
                if !product.kind.isPlant, let onPlaceFurniture {
                    V6PageButton(title: "下一步：去花园布置") {
                        exchangedProduct = nil
                        onPlaceFurniture(product.kind)
                    }
                }
                Button("收下物品，继续逛逛") { exchangedProduct = nil }
                    .frame(minHeight: 44).buttonStyle(V6PressFeedbackStyle())
            }
            .foregroundStyle(ink).padding(24).frame(maxWidth: 330)
            .background(paper, in: RoundedRectangle(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).stroke(border.opacity(0.8)) }
            .padding(.horizontal, 24).accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { exchangedProduct = nil }
        }
    }

    private func guideCompletion(for product: V6BirdShopProduct) -> some View {
        return V6AdaptiveModalContent {
            VStack(spacing: 18) {
                Label("花园入门完成", systemImage: "checkmark.seal.fill")
                    .font(.caption.bold()).foregroundStyle(teal)
                V6CurrentCompanion().frame(height: 130)
                Text("全部完成啦！").font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 12) {
                    Label("认识背包，收好种子和收获", systemImage: "checkmark.circle.fill")
                    Label("自由布置，移动花园里的家具", systemImage: "checkmark.circle.fill")
                    Label("完成第一次商店兑换", systemImage: "checkmark.circle.fill")
                }.font(.subheadline).foregroundStyle(teal)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                    .background(mint, in: RoundedRectangle(cornerRadius: 18))
                Text("\(product.title)已经放进家具背包，回花园找个喜欢的位置摆上吧！")
                    .font(.subheadline).foregroundStyle(ink.opacity(0.8)).multilineTextAlignment(.center)
                if let onPlaceFurniture {
                    V6PageButton(title: "去布置花园") {
                        exchangedProduct = nil; justCompletedShopGuide = false
                        onPlaceFurniture(product.kind)
                    }
                }
                Button("回到花园") {
                    exchangedProduct = nil; justCompletedShopGuide = false
                    onClose()
                }.font(.subheadline.bold()).frame(minHeight: 44).buttonStyle(V6PressFeedbackStyle())
            }
            .foregroundStyle(ink).padding(24).frame(maxWidth: 330)
            .background(paper, in: RoundedRectangle(cornerRadius: 28))
            .overlay { RoundedRectangle(cornerRadius: 28).stroke(border.opacity(0.8)) }
            .padding(24)
        }
        .scrollIndicators(.hidden).defaultScrollAnchor(.center, for: .alignment)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            exchangedProduct = nil; justCompletedShopGuide = false
            onClose()
        }
    }

    private var guideProduct: V6BirdShopProduct? {
        products.first { store.isShopItemUnlocked($0.kind) }
    }

    private var activeShopGuide: ShopGuideStep? {
        guard pendingExchange == nil, exchangedProduct == nil,
              let step = guideStep, step != .welcome else { return nil }
        if step == .product && guideProduct == nil { return nil }
        if step == .exchange && selection.map({ store.canAfford($0.kind) }) != true { return nil }
        return step
    }

    private func shopSpotlight(_ step: ShopGuideStep, frame: CGRect, viewport: CGSize) -> some View {
        let cutout = frame.insetBy(dx: -5, dy: -5)
        let mask = Path { path in
            path.addRect(CGRect(origin: .zero, size: viewport))
            path.addRoundedRect(in: cutout, cornerSize: CGSize(width: 22, height: 22))
        }
        let hint = step == .category ? "点这里，打开家具货架" : step == .product ? "点这件家具，看看详情" : "点这里，确认兑换"
        return ZStack(alignment: .topLeading) {
            Color.black.opacity(0.58)
                .mask { mask.fill(style: FillStyle(eoFill: true)) }
                .contentShape(Rectangle()).onTapGesture { }
                .accessibilityHidden(true)
            Button {
                switch step {
                case .category:
                    category = .decor; page = 0; receipt = nil
                    guideStep = .product
                case .product:
                    if let product = guideProduct { selectedKind = product.kind; receipt = nil; guideStep = .exchange }
                case .exchange: pendingExchange = selection
                case .welcome: break
                }
            } label: {
                RoundedRectangle(cornerRadius: 22)
                    .stroke(V6ProfileStyle.yellow, lineWidth: 3)
                    .frame(width: cutout.width, height: cutout.height)
                    .contentShape(RoundedRectangle(cornerRadius: 22))
            }
            .buttonStyle(V6FullAreaButtonStyle())
            .position(x: frame.midX, y: frame.midY)
            .accessibilityLabel(hint)
            .accessibilityIdentifier("shop-guide-target")
            let hintWidth = max(0, min(viewport.width - 48, 270))
            let hintCenter = CGPoint(
                x: viewport.width > hintWidth + 48
                    ? min(max(frame.midX, hintWidth / 2 + 24), viewport.width - hintWidth / 2 - 24)
                    : viewport.width / 2,
                y: frame.minY > 160 ? frame.minY - 52 : frame.maxY + 52)
            HStack(spacing: 10) {
                V6GuideArrow(from: CGPoint(x: hintCenter.x - hintWidth / 2 + 26, y: hintCenter.y),
                             to: CGPoint(x: frame.midX, y: frame.midY), font: .subheadline.bold())
                Text(hint).fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline.bold()).foregroundStyle(ink)
            .padding(14).frame(width: hintWidth)
            .background(paper, in: RoundedRectangle(cornerRadius: 18))
            .position(hintCenter)
            .allowsHitTesting(false)
            Button("稍后再说") { guideStep = nil }
                .font(.subheadline.bold()).foregroundStyle(.white)
                .frame(minWidth: 88, minHeight: 44)
                .position(x: viewport.width - 68, y: 65)
        }
        .transition(.opacity)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { guideStep = nil }
    }

    private var unavailableProducts: some View {
        VStack(spacing: 16) {
            Image(systemName: "leaf").font(.largeTitle)
            Text(store.content.loadError == nil ? "这类物品暂时没有上架" : "商店暂时无法打开").font(.headline)
            if store.content.loadError != nil {
                Text("植物资料暂时无法读取，请重新打开应用后再试。")
                    .font(.subheadline).multilineTextAlignment(.center)
            }
            Button("返回花园", action: onClose).frame(minHeight: 44)
        }
        .foregroundStyle(ink).frame(maxWidth: .infinity, minHeight: 200)
        .accessibilityIdentifier("bird-shop-unavailable")
    }

    /// Large accessibility text uses the same products in a flowing layout.
    private var accessibleProducts: some View {
        VStack(spacing: 12) {
            ForEach(products) { product in
                productSlot(product, unlocked: store.isShopItemUnlocked(product.kind),
                            lowerShelf: false, scale: 1, displayHalo: true)
                if store.isShopItemUnlocked(product.kind) {
                    Text("\(product.title) · \(product.cost)积分").font(.body)
                }
            }
            pagination
        }
    }
}

private struct V6ShopRewardReveal: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false
    func body(content: Content) -> some View {
        content.opacity(revealed ? 1 : 0)
            .scaleEffect(reduceMotion || revealed ? 1 : 0.95)
            .animation(V6Motion.reward(reduceMotion: reduceMotion), value: revealed)
            .onAppear { revealed = true }
    }
}

private struct V6BirdShopArtwork: View {
    let product: V6BirdShopProduct

    var body: some View {
        Group {
            if product.kind == .ginkgo || product.kind == .dandelion {
                // Preserve Page 2 image-fill crop transforms, including transparent margins.
                let ginkgo = product.kind == .ginkgo
                GeometryReader { geometry in
                    Image(product.imageName)
                        .resizable()
                        .frame(width: geometry.size.width * (ginkgo ? 1.8971 : 8.9571),
                               height: geometry.size.height * (ginkgo ? 4.7321 : 10.1129))
                        .offset(x: -geometry.size.width * (ginkgo ? 0.4523 : 1.9143),
                                y: -geometry.size.height * (ginkgo ? 2.5132 : 2.5565))
                }
                .clipped()
                .contentShape(Rectangle())
                .aspectRatio(product.artworkSize.width / product.artworkSize.height, contentMode: .fit)
                .accessibilityHidden(true)
            } else {
                Image(product.imageName).resizable().scaledToFit().accessibilityHidden(true)
            }
        }
        // Cropping changes pixels, not hit testing. Oversized seed images must
        // never intercept taps on the pager, tabs or neighbouring product slots.
        .allowsHitTesting(false)
    }
}

enum V6BirdShopCategory: CaseIterable, Identifiable {
    case seeds, decor
    var id: Self { self }
    var title: String { self == .seeds ? "种子" : "家具" }
    func pages(for mode: V6ExperienceMode, catalog: V6ContentCatalog = .shared,
               seedIsUnlocked: ((V6GardenObjectKind) -> Bool)? = nil) -> [[V6BirdShopProduct]] {
        guard catalog.loadError == nil else { return [] }
        switch self {
        case .seeds:
            let kinds = catalog.plants.filter {
                $0.capabilities.planting && $0.garden?.seedPrice != nil
            }.compactMap { V6GardenObjectKind(rawValue: $0.id) }
            let unlocked = seedIsUnlocked.map { kinds.filter($0) } ?? kinds
            let listed = unlocked.isEmpty ? Array(kinds.prefix(2)) : unlocked
            return stride(from: 0, to: listed.count, by: 4).map { start in
                listed[start..<min(start + 4, listed.count)].map { .init(kind: $0) }
            }
        case .decor:
            return [
                [.init(kind: .bench), .init(kind: .flowerbox), .init(kind: .lamp)],
                [.init(kind: .observationDesk), .init(kind: .stool), .init(kind: .birdBath)]
            ]
        }
    }

    func products(on page: Int, mode: V6ExperienceMode, catalog: V6ContentCatalog = .shared) -> [V6BirdShopProduct] {
        let pages = pages(for: mode, catalog: catalog)
        guard !pages.isEmpty else { return [] }
        return pages[min(max(0, page), pages.count - 1)]
    }
}

struct V6BirdShopProduct: Identifiable {
    let kind: V6GardenObjectKind
    var id: V6GardenObjectKind { kind }
    var cost: Int { kind.shopCost ?? .max }
    var title: String {
        switch kind {
        case .bench: "花园长椅"
        case .lamp: "暖光路灯"
        case .observationDesk: "观察桌"
        case .stool: "植物小圆凳"
        default: kind.isPlant ? "\(kind.title)种子" : kind.title
        }
    }
    var shortTitle: String {
        switch kind {
        case .bench: "长椅"
        case .flowerbox: "花箱"
        case .observationDesk: "观察桌"
        case .stool: "圆凳"
        case .birdBath: "饮水台"
        default: kind.title
        }
    }
    var imageName: String {
        switch kind {
        case .ginkgo: "BirdShopGinkgoSeed"
        case .dandelion: "BirdShopDandelionSeed"
        default: kind.imageName()
        }
    }
    // Page 2 artwork slots; all items rest on the same shelf baseline.
    var artworkSize: CGSize {
        switch kind {
        case .ginkgo: CGSize(width: 72, height: 28.8654)
        case .dandelion: CGSize(width: 48, height: 42.5143)
        case .bench: CGSize(width: 90, height: 79.9654)
        case .flowerbox: CGSize(width: 92, height: 70.0824)
        case .lamp: CGSize(width: 33.0305, height: 76)
        case .observationDesk: CGSize(width: 91, height: 85.6068)
        case .stool: CGSize(width: 67, height: 77.9866)
        case .birdBath: CGSize(width: 72.5561, height: 80)
        default: CGSize(width: 84, height: 64)
        }
    }
    var glowImageName: String {
        switch kind {
        case .ginkgo: "BirdShopGlowGinkgo"
        case .dandelion: "BirdShopGlowDandelion"
        case .bench: "BirdShopGlowBench"
        case .flowerbox: "BirdShopGlowFlowerbox"
        case .lamp: "BirdShopGlowLamp"
        case .observationDesk: "BirdShopGlowDesk"
        case .stool: "BirdShopGlowStool"
        case .birdBath: "BirdShopGlowBirdBath"
        default: "BirdShopGlowGinkgo"
        }
    }
    var glowSize: CGSize {
        switch kind {
        case .ginkgo: CGSize(width: 120, height: 78)
        case .dandelion: CGSize(width: 100, height: 78)
        case .lamp: CGSize(width: 100, height: 110)
        default: CGSize(width: artworkSize.width + 48, height: artworkSize.height + 34)
        }
    }
    var description: String {
        if kind.isPlant { return "真实发现已解锁 · 兑换后进种子背包" }
        let footprint = kind.footprint
        return "家具背包 · 占地 \(footprint.columns)×\(footprint.rows) 格"
    }
}
