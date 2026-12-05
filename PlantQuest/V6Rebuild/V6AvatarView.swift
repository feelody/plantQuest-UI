import PhotosUI
import SwiftUI
import UIKit

enum V6PresetAvatar: Int, CaseIterable, Identifiable {
    case sprout = 1, daisy, ginkgo, cactus, sunflower, strawberry
    case rose, hydrangea, cherry, maple, camphor, lavender
    case clover, lotus, bluebell, bamboo, tulip, wheat

    var id: Int { rawValue }
    var asset: String { String(format: "V6Avatar%02d", rawValue) }
    var title: String {
        ["小豆芽", "小雏菊", "银杏苗", "小仙人掌", "向日葵", "小草莓",
         "玫瑰", "绣球", "樱花", "枫树", "香樟", "薰衣草",
         "四叶草", "荷花", "蓝铃花", "竹子", "郁金香", "麦穗"][rawValue - 1]
    }
}

enum V6CompanionCrown: String, CaseIterable, Identifiable {
    case sprout, leaf, flower, fruit, ginkgo, compound
    case chineseElm, planeTree, magnolia, camphor, osmanthus, privet, loquat
    case cherry, weepingWillow, goldenrainTree, purpleleafPlum, japaneseMaple
    case deodarCedar, dawnRedwood, southernMagnolia, chineseFloweringCrabapple
    case crapeMyrtle, chineseHolly, oleander
    var id: Self { self }
    var asset: String { "V6Companion\(rawValue.prefix(1).uppercased())\(rawValue.dropFirst())" }
    static var basicCases: [Self] { [.sprout, .leaf, .flower, .fruit, .ginkgo, .compound] }
    static var plantCases: [Self] { allCases.filter { !basicCases.contains($0) } }

    /// The model boundary still returns pending until a species has actually
    /// been confirmed. These keys only describe future unlock conditions.
    var speciesKeys: Set<String> {
        switch self {
        case .chineseElm: ["chineseelm"]
        case .planeTree: ["planetree"]
        case .magnolia: ["magnolia"]
        case .camphor: ["camphor"]
        case .osmanthus: ["osmanthus"]
        case .privet: ["privet"]
        case .loquat: ["loquat"]
        case .cherry: ["cherry"]
        case .weepingWillow: ["weepingwillow"]
        case .goldenrainTree: ["goldenraintree"]
        case .purpleleafPlum: ["purpleleafplum"]
        case .japaneseMaple: ["japanesemaple", "maple"]
        case .deodarCedar: ["deodarcedar"]
        case .dawnRedwood: ["dawnredwood"]
        case .southernMagnolia: ["southernmagnolia"]
        case .chineseFloweringCrabapple: ["chinesefloweringcrabapple"]
        case .crapeMyrtle: ["crapemyrtle"]
        case .chineseHolly: ["chineseholly"]
        case .oleander: ["oleander"]
        default: []
        }
    }
    var title: String {
        switch self {
        case .sprout: "萌芽"
        case .leaf: "叶芽"
        case .flower: "开花"
        case .fruit: "结果"
        case .ginkgo: "银杏"
        case .compound: "复叶"
        case .chineseElm: "榆树"
        case .planeTree: "悬铃木"
        case .magnolia: "玉兰"
        case .camphor: "香樟"
        case .osmanthus: "桂花"
        case .privet: "女贞"
        case .loquat: "枇杷"
        case .cherry: "樱花"
        case .weepingWillow: "垂柳"
        case .goldenrainTree: "栾树"
        case .purpleleafPlum: "紫叶李"
        case .japaneseMaple: "槭树"
        case .deodarCedar: "雪松"
        case .dawnRedwood: "水杉"
        case .southernMagnolia: "广玉兰"
        case .chineseFloweringCrabapple: "海棠"
        case .crapeMyrtle: "紫薇"
        case .chineseHolly: "冬青"
        case .oleander: "夹竹桃"
        }
    }
}

/// Avatar images are session state. Future account adapters can persist the
/// selection without writing credentials or photo bytes into the garden save.
enum V6AvatarSelection {
    case companion
    case preset(V6PresetAvatar)
    case photo(UIImage)
}

struct V6AvatarView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    var selection: V6AvatarSelection? = nil

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Circle().fill(V6ProfileStyle.mint)
                switch selection ?? store.selectedAvatar {
                case .companion:
                    V6CurrentCompanion()
                        .padding(geometry.size.width * 0.14)
                case .preset(let avatar):
                    V6PresetAvatarArtwork(avatar:avatar)
                case .photo(let photo):
                    Image(uiImage: photo).resizable().scaledToFill()
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(Circle())
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The source tiles include a four-pixel export gutter; exclude it consistently
/// in both the chooser and the circular profile image.
struct V6PresetAvatarArtwork: View {
    let avatar: V6PresetAvatar
    var body: some View {
        Image(avatar.asset).resizable().aspectRatio(1,contentMode:.fit)
            .scaleEffect(96.0 / 88.0).clipped()
    }
}

struct V6AvatarPickerView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @State private var photoItem: PhotosPickerItem?
    @State private var cropPhoto: AvatarPhoto?
    @State private var photoError: String?
    @State private var loadingPhoto = false
    @State private var showsCrowns = false

    private struct AvatarPhoto: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            V6PageHeader(title: "选择头像")
            Text("从三种来源选择你喜欢的样子")
                .font(.system(size: 13)).foregroundStyle(V6ProfileStyle.muted)
                .padding(.horizontal, 24)
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("种子伙伴").font(.headline)
                    Button {
                        store.chooseAvatar(.companion)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            V6AvatarView(selection: .companion).frame(width: 71, height: 71)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("使用种子伙伴作为头像").font(.system(size: 17, weight: .bold))
                                Text("头像会随你佩戴的冠饰变化")
                                    .font(.system(size: 12)).foregroundStyle(V6ProfileStyle.muted)
                            }
                            Spacer(minLength: 0)
                            Image(systemName:isCompanionSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(V6ProfileStyle.teal)
                        }
                        .padding(10)
                        .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 22))
                    }
                    Button(action: { showsCrowns = true }) {
                        Text("更换种子伙伴冠饰 ›")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    photoSelection
                    Text("预设头像").font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 11) {
                        ForEach(V6PresetAvatar.allCases) { avatar in
                            Button {
                                store.chooseAvatar(.preset(avatar))
                                dismiss()
                            } label: {
                                VStack(spacing: 3) {
                                    V6PresetAvatarArtwork(avatar:avatar)
                                        .clipShape(RoundedRectangle(cornerRadius: 11))
                                    Text(avatar.title).font(.system(size: 10, weight: .bold))
                                        .lineLimit(1).minimumScaleFactor(0.85)
                                }
                                .padding(5)
                                .background(.white, in: RoundedRectangle(cornerRadius: 14))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(isSelected(avatar) ? V6ProfileStyle.coral : V6ProfileStyle.line,
                                                lineWidth: isSelected(avatar) ? 2 : 1)
                                }
                            }
                            .accessibilityAddTraits(isSelected(avatar) ? .isSelected : [])
                        }
                    }

                }
                .padding(.horizontal, 24).padding(.vertical, 16)
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .buttonStyle(V6PressFeedbackStyle())
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .v6BackSwipeSurface()
        .environment(\.v6NavigationBack,nil)
        .task(id: photoItem) {
            guard let photoItem else { return }
            loadingPhoto = true
            defer { loadingPhoto = false }
            do {
                guard let data = try await photoItem.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { throw CocoaError(.fileReadCorruptFile) }
                guard !Task.isCancelled else { return }
                photoError = nil
                cropPhoto = AvatarPhoto(image: image)
            } catch { photoError = "照片读取失败，请重新选择。" }
        }
        .fullScreenCover(item:$cropPhoto,onDismiss:{ photoItem = nil }) { photo in
            V6AvatarCropView(image: photo.image) { image in
                do {
                    try store.chooseLocalAvatar(image)
                    cropPhoto = nil
                    dismiss()
                } catch {
                    cropPhoto = nil
                    photoError = "头像保存失败，请重新选择。"
                }
            }
        }
        .fullScreenCover(isPresented: $showsCrowns) { V6CompanionPickerView() }
    }

    private var isCompanionSelected: Bool {
        if case .companion = store.selectedAvatar { true } else { false }
    }
    private var photoSelection: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("自定义头像").font(.headline)
            PhotosPicker(selection:$photoItem,matching:.images) {
                HStack(spacing:12) {
                    Image(systemName:"photo.badge.plus").font(.title2).foregroundStyle(V6ProfileStyle.teal)
                    VStack(alignment:.leading,spacing:5) {
                        Text("从相册选择并裁剪").font(.subheadline.weight(.semibold))
                        Text("仅保存在此设备，不上传").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    Spacer(minLength:0)
                    if loadingPhoto { ProgressView() }
                    else { Image(systemName:"chevron.right").font(.caption.bold()) }
                }.frame(minHeight:52).padding(16)
                    .background(.white,in:RoundedRectangle(cornerRadius:20))
                    .overlay { RoundedRectangle(cornerRadius:20).stroke(V6ProfileStyle.line) }
            }.disabled(loadingPhoto)
            if let photoError { Text(photoError).font(.caption).foregroundStyle(.red) }
        }
    }

    private func isSelected(_ avatar: V6PresetAvatar) -> Bool {
        if case .preset(let current) = store.selectedAvatar { current == avatar } else { false }
    }
}

/// The same bounded transform drives the editor, circular preview and renderer.
/// Offset is in viewport points; cover scaling prevents any blank crop edges.
struct V6AvatarCropTransform {
    let imageSize: CGSize
    let side: CGFloat
    let zoom: CGFloat
    let offset: CGSize

    var displaySize: CGSize {
        let scale = max(side / imageSize.width, side / imageSize.height) * zoom
        return CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }
    var boundedOffset: CGSize {
        let limitX = max(0, (displaySize.width - side) / 2)
        let limitY = max(0, (displaySize.height - side) / 2)
        return CGSize(width: min(limitX, max(-limitX, offset.width)),
                      height: min(limitY, max(-limitY, offset.height)))
    }
    var drawRect: CGRect {
        CGRect(x: (side - displaySize.width) / 2 + boundedOffset.width,
               y: (side - displaySize.height) / 2 + boundedOffset.height,
               width: displaySize.width, height: displaySize.height)
    }
}

struct V6AvatarCropView: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onUse: (UIImage) -> Void
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var liveZoom: CGFloat = 1
    @GestureState private var liveDrag: CGSize = .zero

    var body: some View {
        GeometryReader { geometry in
            let side = min(329, geometry.size.width - 48)
            let transform = V6AvatarCropTransform(imageSize: image.size, side: side,
                zoom: min(4, max(1, zoom * liveZoom)),
                offset: CGSize(width: offset.width + liveDrag.width, height: offset.height + liveDrag.height))
            ScrollView {
                VStack(spacing: 24) {
                    V6PageHeader(title: "裁剪个人头像")
                    VStack(alignment: .leading, spacing: 12) {
                        Text("调整照片，留下喜欢的部分").font(.headline)
                        Text("拖动照片或双指缩放，保存后显示为圆形。")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(17)
                    .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 22))
                    .padding(.horizontal, 20)
                    croppedImage(transform: transform, side: side)
                        .overlay { Circle().stroke(.white.opacity(0.85), lineWidth: 2).padding(side * 0.1) }
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .gesture(DragGesture().updating($liveDrag) { value, state, _ in
                            state = value.translation
                        }.onEnded { value in
                            offset = V6AvatarCropTransform(imageSize: image.size, side: side, zoom: zoom,
                                offset: CGSize(width: offset.width + value.translation.width,
                                               height: offset.height + value.translation.height)).boundedOffset
                        })
                        .simultaneousGesture(MagnifyGesture().updating($liveZoom) { value, state, _ in
                            state = value.magnification
                        }.onEnded { value in
                            zoom = min(4, max(1, zoom * value.magnification))
                            offset = V6AvatarCropTransform(imageSize: image.size, side: side,
                                                          zoom: zoom, offset: offset).boundedOffset
                        })
                        .accessibilityLabel("头像裁剪照片")
                    HStack {
                        Text("缩放").font(.caption)
                        Slider(value: $zoom, in: 1...4).accessibilityLabel("照片缩放比例")
                        Button(action: { offset = .zero }) {
                            Text("居中")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                    }.padding(.horizontal, 32)
                    Text("头像预览").font(.headline)
                    croppedImage(transform: transform, side: 96).clipShape(Circle())
                    HStack(spacing: 16) {
                        Button(action: { dismiss() }) {
                            Text("重新选择")
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(V6ProfileStyle.mint, in: Capsule())
                                .contentShape(Rectangle())
                        }
                        Button(action: { onUse(render(transform)) }) {
                            Text("使用头像")
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(V6ProfileStyle.coral, in: Capsule())
                                .contentShape(Rectangle())
                        }
                    }.font(.headline).padding(.horizontal, 24).padding(.bottom, 20)
                }
            }
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .buttonStyle(V6PressFeedbackStyle())
        .v6BackSwipeSurface()
        .environment(\.v6NavigationBack,nil)
    }

    private func croppedImage(transform: V6AvatarCropTransform, side: CGFloat) -> some View {
        let ratio = side / transform.side
        return Image(uiImage: image).resizable()
            .frame(width: transform.displaySize.width * ratio, height: transform.displaySize.height * ratio)
            .offset(x: transform.boundedOffset.width * ratio, y: transform.boundedOffset.height * ratio)
            .frame(width: side, height: side).clipped()
    }

    private func render(_ transform: V6AvatarCropTransform) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 1024, height: 1024), format: format).image { context in
            context.cgContext.scaleBy(x: 1024 / transform.side, y: 1024 / transform.side)
            image.draw(in: transform.drawRect)
        }
    }
}

struct V6CompanionPickerView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: V6CompanionCrown = .sprout
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        VStack(spacing: 0) {
            V6PageHeader(title: "选择种子伙伴")
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("头顶的植物，陪你记录不同发现")
                        .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    VStack(spacing: 16) {
                        V6CompanionArtwork(crown: selected).frame(height: 166)
                            .id(selected).transition(.opacity)
                        Text(selected.title).font(.title2.bold())
                        Text(store.canWearCrown(selected) ? "会陪你记录每一次发现" : "继续真实探索，解锁这款冠饰")
                            .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 20)
                    .background(V6ProfileStyle.mint, in: RoundedRectangle(cornerRadius: 28))
                    Text("基本冠饰").font(.subheadline.bold())
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(V6CompanionCrown.basicCases) { crown in
                                crownButton(crown).frame(width: 54)
                            }
                        }
                    }
                    Text("植物专属冠饰").font(.subheadline.bold())
                    LazyVGrid(columns: columns, spacing: 9) {
                        ForEach(V6CompanionCrown.plantCases) { crown in crownButton(crown) }
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
            V6PageButton(title: "选用这位伙伴") {
                store.wearCrown(selected)
                dismiss()
            }.disabled(!store.canWearCrown(selected))
                .opacity(store.canWearCrown(selected) ? 1 : 0.5)
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
        }
        .foregroundStyle(V6ProfileStyle.ink)
        .background(V6ProfileStyle.paper.ignoresSafeArea())
        .buttonStyle(V6PressFeedbackStyle())
        .v6BackSwipeSurface()
        .environment(\.v6NavigationBack,nil)
        .onAppear { selected = store.companionCrown }
    }

    private func crownButton(_ crown: V6CompanionCrown) -> some View {
        Button {
            withAnimation(V6Motion.controls(reduceMotion: reduceMotion)) { selected = crown }
        } label: {
            VStack(spacing: 4) {
                V6CompanionArtwork(crown: crown).frame(height: 48)
                    .opacity(store.canWearCrown(crown) ? 1 : 0.62)
                    .overlay(alignment: .topTrailing) {
                        if !store.canWearCrown(crown) {
                            Image(systemName: "lock.fill").font(.system(size: 10))
                                .foregroundStyle(V6ProfileStyle.muted)
                        }
                    }
                Text(crown.title).font(.system(size: 10))
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity, minHeight: 80)
            .background(.white, in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15)
                .stroke(selected == crown ? V6ProfileStyle.coral : V6ProfileStyle.line,
                        lineWidth: selected == crown ? 2 : 1) }
        }
        .accessibilityLabel("\(crown.title)\(store.canWearCrown(crown) ? "" : "，待解锁")")
        .accessibilityAddTraits(selected == crown ? .isSelected : [])
    }
}
