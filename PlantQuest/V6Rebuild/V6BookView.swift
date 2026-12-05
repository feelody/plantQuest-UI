import SwiftUI

/// The collection exposes names and artwork only after that species has an
/// archive. Reserved positions remain anonymous, including accessibility text.
struct V6BookView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var filter: PlantFilter = .all
    @ScaledMetric(relativeTo: .body) private var specimenHeight = 244.0
    let onDetail: (V6GardenObjectKind) -> Void
    let onExplore: () -> Void

    private enum PlantFilter: String, CaseIterable, Identifiable {
        case all = "全部", trees = "树木", flowers = "花草"
        var id: Self { self }
    }
    private var catalogue: [V6GardenObjectKind] { V6ContentCatalog.shared.plants.compactMap { V6GardenObjectKind(rawValue: $0.id) } }
    private var collected: Set<V6GardenObjectKind> { store.collectedPlantKinds }
    private var visibleGroups: [PlantFilter] { filter == .all ? [.trees, .flowers] : [filter] }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
              count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
    }

    private func kinds(in group: PlantFilter) -> [V6GardenObjectKind] {
        catalogue.filter { ($0.definition?.category == .tree) == (group == .trees) }
    }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "植物图鉴", accessory: AnyView(
                Text("已发现 \(collected.count) 种").font(.caption.weight(.semibold))
                    .foregroundStyle(V6ProfileStyle.teal).fixedSize()
            ))
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24, pinnedViews: [.sectionHeaders]) {
                    cover
                    Section {
                        ForEach(visibleGroups) { group in
                            specimenSection(group)
                        }
                    } header: {
                        categoryTabs
                    }
                }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
            }
            Button(action: onExplore) {
                Text("继续发现植物  →").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 53)
                    .background(V6ProfileStyle.coral, in: Capsule())
            }.padding(.horizontal, 21).padding(.vertical, 12)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .buttonStyle(V6PressFeedbackStyle())
        .onChange(of:filter) { _,_ in V6SoundEffects.shared.play(.page) }
    }

    private var categoryTabs: some View {
        HStack(spacing: 0) {
            ForEach(PlantFilter.allCases) { option in
                Button { filter = option } label: {
                    VStack(spacing: 12) {
                        Text(option.rawValue)
                            .font(.subheadline.weight(filter == option ? .bold : .medium))
                            .foregroundStyle(filter == option ? V6ProfileStyle.teal : V6ProfileStyle.muted)
                        Capsule()
                            .fill(filter == option ? V6ProfileStyle.teal : .clear)
                            .frame(height: 3)
                    }
                    .padding(.top, 14)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(filter == option ? .isSelected : [])
            }
        }
        .background(alignment: .bottom) { V6ProfileStyle.line.frame(height: 1) }
        .padding(.bottom, 12)
        .background(V6ProfileStyle.paper)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("植物分类")
    }

    private func specimenSection(_ group: PlantFilter) -> some View {
        let plants = kinds(in: group)
        let discovered = plants.filter { collected.contains($0) }.count
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(group.rawValue).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 12)
                Text("已发现 \(discovered) / \(plants.count) 种")
                    .font(.caption).monospacedDigit().foregroundStyle(V6ProfileStyle.muted)
            }
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(plants) { kind in
                    if collected.contains(kind) {
                        Button { onDetail(kind) } label: { specimenCard(kind) }
                    } else { placeholder }
                }
            }
        }
    }

    private var cover: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 27).fill(V6ProfileStyle.mint)
            Capsule().fill(V6ProfileStyle.teal).frame(width: 12, height: 145)
            HStack(spacing: 16) {
                Text("发现就在身边")
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                Group {
                    if collected.contains(.ginkgo) {
                        Image("GardenPlantGinkgoMature").resizable().scaledToFit()
                    } else {
                        Image(systemName: "questionmark")
                            .font(.system(size: 40, weight: .light))
                            .foregroundStyle(V6ProfileStyle.teal.opacity(0.5))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 19))
                    }
                }
                .frame(width: 95, height: 109)
                .accessibilityHidden(true)
            }
            .padding(.leading, 23).padding(.trailing, 18).padding(.vertical, 24)
        }.frame(minHeight: 185)
    }

    private func specimenCard(_ kind: V6GardenObjectKind) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            V6CatalogPlantArtwork(kind: kind)
                .frame(height: 112)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(kind == .ginkgo ? V6ProfileStyle.yellow : V6ProfileStyle.mint)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(kind.title).font(.headline)
                    Spacer(minLength: 6)
                    Image(systemName: "arrow.up.right").font(.caption.bold()).foregroundStyle(V6ProfileStyle.coral)
                        .accessibilityHidden(true)
                }
                Text(kind.definition?.summary ?? "留下一页自己的发现")
                    .font(.caption).lineSpacing(3).foregroundStyle(V6ProfileStyle.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, minHeight: specimenHeight, alignment: .topLeading)
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(V6ProfileStyle.line, lineWidth: 1) }
        .accessibilityElement(children: .combine)
    }

    private var placeholder: some View {
        VStack(spacing: 0) {
            Text("?").font(.system(size: 38, weight: .medium)).foregroundStyle(V6ProfileStyle.teal.opacity(0.5))
                .frame(height: 112)
                .frame(maxWidth: .infinity).padding(.vertical, 14)
                .background(V6ProfileStyle.line.opacity(0.35))
            Text("待发现").font(.subheadline.weight(.semibold)).foregroundStyle(V6ProfileStyle.muted)
                .padding(18)
        }
        .frame(maxWidth: .infinity, minHeight: specimenHeight, alignment: .top)
        .background(.white.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(V6ProfileStyle.line, style: StrokeStyle(lineWidth: 1, dash: [5, 5])) }
        .accessibilityElement(children: .ignore).accessibilityLabel("待发现的植物，探索后解锁")
    }
}

struct V6BookDetailView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let kind: V6GardenObjectKind
    let onArchive: () -> Void

    private var archive: V6PlantArchive? { store.current.archives.first { $0.species == kind.rawValue } }

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "\(kind.title)图鉴", kicker: "物种知识")
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    speciesIntroduction
                    if let definition = kind.definition {
                        knowledgeSection("看哪里能认出它", symbol: "leaf") {
                            ForEach(Array(definition.traits.enumerated()), id: \.offset) { index, item in
                                if index > 0 { Divider().overlay(V6ProfileStyle.line) }
                                trait(item.title, item.detail)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Label("观察小提示", systemImage: "eye")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(V6ProfileStyle.ink)
                                Text(definition.observationTip)
                            }
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 14))
                        }
                        knowledgeSection("它会怎么变化", symbol: "calendar") {
                            Text(definition.season)
                        }
                    }
                    knowledgeSection("它喜欢怎样的地方", symbol: "sun.max") {
                        Text(kind.definition?.habitat ?? "")
                    }
                    knowledgeSection("延伸阅读", symbol: "book") {
                        DisclosureGroup {
                            Text(kind.definition?.season ?? "").padding(.top, 12)
                        } label: {
                            Text("叶片与季节").font(.headline).foregroundStyle(V6ProfileStyle.ink)
                        }
                        .tint(V6ProfileStyle.teal)
                    }
                    if kind.canViewTwin {
                        VStack(alignment: .leading, spacing: 10) {
                            Button(action: onArchive) {
                                HStack(spacing: 12) {
                                    Text(archive == nil ? "查看\(kind.title)的数字分身" : "查看这株\(kind.title)的分身")
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                    Image(systemName: "arrow.right").accessibilityHidden(true)
                                }
                                .font(.headline).foregroundStyle(.white)
                                .padding(16).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                                .background(V6ProfileStyle.teal, in: RoundedRectangle(cornerRadius: 16))
                            }
                            Text(archive == nil ? "了解它的不同阶段" : "生长时间线和真实手帐")
                                .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                        }
                    }
                }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 28)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .buttonStyle(V6PressFeedbackStyle())
    }

    private var speciesIntroduction: some View {
        VStack(alignment: .leading, spacing: 0) {
            V6CatalogPlantArtwork(kind: kind).frame(height: 160)
                .padding(20).frame(maxWidth: .infinity)
                .background(V6ProfileStyle.mint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(kind.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(kind.definition?.scientificName ?? "物种百科")
                    .font(.subheadline).italic().foregroundStyle(V6ProfileStyle.muted)
                if let summary = kind.definition?.summary {
                    Text(summary).font(.callout).foregroundStyle(V6ProfileStyle.muted)
                        .padding(.top, 4).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(V6ProfileStyle.line) }
    }

    private func knowledgeSection<Content: View>(_ title: String, symbol: String,
                                               @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Label(title, systemImage: symbol)
                .font(.title3.bold()).foregroundStyle(V6ProfileStyle.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 16)
                .background(V6ProfileStyle.mint.opacity(0.7))
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 16, content: content)
                .font(.callout).foregroundStyle(V6ProfileStyle.muted).lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).stroke(V6ProfileStyle.line) }
    }

    private func trait(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline).foregroundStyle(V6ProfileStyle.ink)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Some encyclopedia-only species have no authored garden sprite yet.
/// Their knowledge remains available with an explicit neutral placeholder.
private struct V6CatalogPlantArtwork: View {
    let kind: V6GardenObjectKind
    var body: some View {
        if let asset = kind.definition?.thumbnail.asset, let image = UIImage(named: asset) {
            Image(uiImage: image).resizable().scaledToFit()
        } else {
            Image(systemName: kind.definition?.thumbnail.symbol ?? "leaf")
                .resizable().scaledToFit().foregroundStyle(V6ProfileStyle.teal).padding(22)
        }
    }
}
