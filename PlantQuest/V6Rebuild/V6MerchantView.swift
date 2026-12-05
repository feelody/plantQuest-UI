import SwiftUI

/// Small vector inventory icons; the furniture and character use Figma artwork.
struct V6HarvestMaterialArtwork: View {
    let materialID: String
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 48
            context.scaleBy(x: scale, y: scale)
            let brown = Color(red: 0.46, green: 0.28, blue: 0.13)
            func seed(_ rect: CGRect, _ color: Color) {
                context.fill(Path(ellipseIn: rect), with: .color(color))
                context.stroke(Path(ellipseIn: rect), with: .color(brown.opacity(0.7)), lineWidth: 1)
            }
            switch materialID {
            case "ginkgo":
                seed(CGRect(x: 7, y: 14, width: 23, height: 26), .orange.opacity(0.75))
                seed(CGRect(x: 24, y: 20, width: 18, height: 22), .yellow)
            case "camphor":
                seed(CGRect(x: 8, y: 22, width: 18, height: 18), Color(red: 0.20, green: 0.22, blue: 0.32))
                seed(CGRect(x: 24, y: 17, width: 18, height: 18), Color(red: 0.29, green: 0.25, blue: 0.37))
                seed(CGRect(x: 21, y: 7, width: 14, height: 8), .green.opacity(0.7))
            case "maple":
                var wing = Path(); wing.move(to: CGPoint(x: 24, y: 35))
                wing.addQuadCurve(to: CGPoint(x: 5, y: 9), control: CGPoint(x: 0, y: 28))
                wing.addQuadCurve(to: CGPoint(x: 24, y: 35), control: CGPoint(x: 25, y: 6))
                wing.addQuadCurve(to: CGPoint(x: 43, y: 9), control: CGPoint(x: 24, y: 5))
                wing.addQuadCurve(to: CGPoint(x: 24, y: 35), control: CGPoint(x: 49, y: 30))
                context.fill(wing, with: .color(.orange.opacity(0.55)))
                context.stroke(wing, with: .color(brown), lineWidth: 1)
                seed(CGRect(x: 19, y: 29, width: 10, height: 12), brown)
            case "sunflower":
                for x in [8.0, 23.0] {
                    seed(CGRect(x: x, y: 9, width: 14, height: 31), Color(red: 0.29, green: 0.24, blue: 0.19))
                    var stripe = Path(); stripe.move(to: CGPoint(x: x + 7, y: 13)); stripe.addLine(to: CGPoint(x: x + 7, y: 35))
                    context.stroke(stripe, with: .color(.white.opacity(0.8)), lineWidth: 2)
                }
            default:
                for i in 0..<12 {
                    let a = Double(i) * .pi / 6
                    var line = Path(); line.move(to: CGPoint(x: 24, y: 23))
                    line.addLine(to: CGPoint(x: 24 + cos(a) * 17, y: 23 + sin(a) * 17))
                    context.stroke(line, with: .color(Color(red: 0.50, green: 0.60, blue: 0.48)), lineWidth: 1)
                }
                seed(CGRect(x: 21, y: 22, width: 6, height: 18), brown)
            }
        }
        .accessibilityHidden(true)
    }
}

struct V6MerchantView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @EnvironmentObject private var cloud: V6CloudAccount
    @Environment(\.dismiss) private var dismiss
    let onPlaceFurniture: (V6GardenObjectKind) -> Void
    @State private var confirming: V6HarvestCatalog.Furniture?
    @State private var confirmingVisitIndex = 0
    @State private var completed: V6HarvestCatalog.Furniture?
    @State private var processing = false
    @State private var message: String?
    private let ink = Color(red: 0.07, green: 0.24, blue: 0.29)
    private let cream = Color(red: 1, green: 0.98, blue: 0.92)

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                ScrollView {
                    VStack(spacing: 20) {
                        Image(store.merchantIsPresent ? "GardenMerchantCart" : "GardenMerchantBack")
                            .resizable().scaledToFit().frame(maxWidth: 290).frame(height: 175)
                            .accessibilityHidden(true)
                        if let visit = store.merchantVisit, visit.isPresent(at: store.gardenNow) {
                            Text(visit.index == 0 ? "初次见面！带种实来换一件花园家具吧。" : "又见面啦，看看这次带来了什么！")
                                .font(.headline).multilineTextAlignment(.center)
                            Text("还会停留 \(Self.remaining(visit.leavesAt.timeIntervalSince(store.gardenNow)))")
                                .font(.subheadline).foregroundStyle(.secondary)
                            if let catalog = V6HarvestCatalog.shared {
                                ForEach(catalog.furniture.filter { visit.offers.contains($0.id) }) { item in
                                    offer(item, visit: visit, catalog: catalog)
                                }
                            }
                        } else {
                            Text("行商已经启程").font(.title2.bold())
                            Text("种实会好好留在背包里，等下次见面再交换吧。")
                                .font(.subheadline).multilineTextAlignment(.center)
                        }
                        if let completed {
                            VStack(spacing: 10) {
                                Text("\(completed.title)已放进家具背包").font(.headline)
                                Button("立即摆放") { onPlaceFurniture(completed.kind); dismiss() }
                                    .buttonStyle(.borderedProminent).disabled(processing)
                            }.padding().frame(maxWidth: .infinity).background(.white, in: RoundedRectangle(cornerRadius: 18))
                        }
                        if let pending = store.pendingMerchantRedemption,
                           let item = V6HarvestCatalog.shared?.item(pending.kind) {
                            Button("确认上次兑换结果") { exchange(item, visitIndex: pending.visitIndex) }
                                .buttonStyle(.bordered).disabled(processing)
                        }
                        if let message { Text(message).font(.subheadline).accessibilityAddTraits(.updatesFrequently) }
                        Text("收获物在背包「收获」中查看。家具可以重复兑换。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.padding(20).frame(maxWidth: 600).frame(maxWidth: .infinity)
                }
            }
            .background(cream.ignoresSafeArea()).foregroundStyle(ink)
            .navigationTitle("刺猬行商").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.disabled(processing) } }
            .confirmationDialog("确认兑换", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), titleVisibility: .visible) {
                if let item = confirming {
                    Button("兑换\(item.title)") { exchange(item, visitIndex: confirmingVisitIndex) }
                }
                Button("取消", role: .cancel) { confirming = nil }
            } message: {
                if let item = confirming { Text("消耗所列种实，兑换 1 件\(item.title)并放入家具背包。") }
            }
        }.tint(ink).interactiveDismissDisabled(processing)
    }

    private func offer(_ item: V6HarvestCatalog.Furniture, visit: V6MerchantVisit, catalog: V6HarvestCatalog) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 18) {
                Image(item.asset).resizable().scaledToFit().frame(width: 105, height: 105).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 7) {
                    Text(item.title).font(.headline)
                    Text("占地 \(item.columns)×\(item.rows) 格").font(.caption).foregroundStyle(.secondary)
                    ForEach(catalog.materials.filter { item.recipe[$0.id] != nil }) { material in
                        let required = item.recipe[material.id, default: 0]
                        let owned = store.harvestMaterials[material.id, default: 0]
                        HStack(spacing: 5) {
                            V6HarvestMaterialArtwork(materialID: material.id).frame(width: 25, height: 25)
                            Text("\(material.title) \(owned)/\(required)").font(.caption)
                            if owned < required { Text("还差 \(required - owned)").font(.caption.bold()).foregroundStyle(.orange) }
                        }.accessibilityElement(children: .combine)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                confirmingVisitIndex = visit.index; confirming = item
            } label: {
                HStack { if processing { ProgressView() }; Text(processing ? "正在确认…" : "用种实兑换") }
                    .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(processing || !store.canExchangeWithMerchant(item))
            .accessibilityIdentifier("merchant-exchange-\(item.id)")
        }.padding(16).background(.white, in: RoundedRectangle(cornerRadius: 22))
    }

    private func exchange(_ item: V6HarvestCatalog.Furniture, visitIndex: Int) {
        guard !processing else { return }
        processing = true; message = nil
        Task { @MainActor in
            defer { processing = false }
            do {
                let usesCloud = store.mode == .formal && cloud.session != nil
                // A reopened panel first resolves the persisted mutation. It must
                // never buy a second item while a previous result is uncertain.
                let outstanding = store.current.cloudPendingWrites?.first { $0.reason == "行商兑换" }
                if usesCloud { try await cloud.synchronizeNow() }
                if let outstanding, usesCloud {
                    let old = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: outstanding.snapshot)
                    completed = old.merchantRedemption.flatMap { V6HarvestCatalog.shared?.item($0.kind) }
                } else {
                    try store.exchangeWithMerchant(item.kind, visitIndex: visitIndex)
                    if usesCloud { try await cloud.synchronizeNow() }
                    completed = item
                }
                V6SoundEffects.shared.play(.success)
            } catch {
                message = error.localizedDescription
                if store.current.cloudPendingWrites?.contains(where: { $0.reason == "行商兑换" }) == true {
                    message = "兑换结果待联网确认，已保存这次请求。重新尝试会先确认原结果。"
                }
                V6SoundEffects.shared.play(.notice)
            }
        }
    }

    static func remaining(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(ceil(seconds / 60)))
        if minutes >= 60 { return "\(minutes / 60) 小时 \(minutes % 60) 分钟" }
        return "\(minutes) 分钟"
    }
}
