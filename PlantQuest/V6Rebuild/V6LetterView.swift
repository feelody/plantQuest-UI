import SwiftUI

struct V6GardenLetter: Identifiable {
    let id: UUID
    let archiveID: UUID
    let nickname: String
    let location: String?
    let photo: V6ObservationPhoto
    let isExample: Bool
    var target: V6RevisitIntent = .leafColor
    var definition: V6TaskDefinition? = nil
}

struct V6ObservationImage: View {
    @EnvironmentObject private var store: V6ExperienceStore
    let photo: V6ObservationPhoto
    var body: some View {
        Group {
            if photo.origin == .example {
                Image(UIImage(named: photo.imagePath) != nil ? photo.imagePath : "V6GinkgoExamplePhoto")
                    .resizable().scaledToFill()
            } else if let url = store.photoURL(photo), let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.gray.opacity(0.15).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
            }
        }
    }
}

struct V6LetterEntryView: View {
    @EnvironmentObject private var store: V6ExperienceStore
    @State private var showingEnvironment = false
    var onClose: (() -> Void)?
    var preservesGarden = false
    let onLetter: (UUID) -> Void

    var body: some View {
        ZStack {
            if !preservesGarden { GeometryReader { geometry in
                V6GardenBackdrop()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped()
            }.ignoresSafeArea().accessibilityHidden(true) }
            Color.black.opacity(0.08).ignoresSafeArea()
            VStack(spacing: 24) {
                V6PageHeader(title: "花园信箱", onBack: onClose, horizontalInset: 0)
                    .background(V6ProfileStyle.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: 25))
                    .padding(.horizontal, 16)
                ScrollView { inbox }
            }
            if showingEnvironment {
                V6EnvironmentInboxView(onClose: { showingEnvironment = false }, onInspect: { store.inspectEnvironmentPlant(); showingEnvironment = false; onClose?() })
            }
        }.foregroundStyle(V6ProfileStyle.ink).toolbar(.hidden, for: .navigationBar)
            .buttonStyle(V6PressFeedbackStyle()).accessibilityAddTraits(preservesGarden ? .isModal : [])
            .v6BackSwipeSurface(resetOn:showingEnvironment, revealsUnderlyingPage:preservesGarden && !showingEnvironment)
    }

    private var inbox: some View {
        VStack(spacing: 20) {
            if !store.environmentLetters.isEmpty {
                Button { showingEnvironment = true } label: {
                    HStack { Text("植物与环境来信").font(.headline); Spacer(); Image(systemName: "chevron.right") }
                        .padding(18).frame(maxWidth: .infinity).background(.white, in: RoundedRectangle(cornerRadius: 22))
                }
            }
            if store.letters.isEmpty && store.environmentLetters.isEmpty {
                Image("V6ProfileFriendEnvelope").resizable().scaledToFit().frame(width: 100, height: 80)
                Text("信箱里暂时没有来信").font(.title3.bold())
                Text("认识一株真实植物后，留意它带来的线索。")
                    .font(.subheadline).foregroundStyle(V6ProfileStyle.muted).multilineTextAlignment(.center)
            } else {
                Text(store.hasUnreadLetters ? "信箱里有一封信" : "读过的信，也留在这里").font(.title2.bold())
                ForEach(store.letters) { letter in
                    Button { onLetter(letter.id) } label: {
                        HStack(spacing: 16) {
                            Image("V6ProfileFriendEnvelope").resizable().scaledToFit().frame(width: 65, height: 52)
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(letter.nickname)来信").font(.headline)
                                Text(letter.definition?.letter.title ?? "看看植物带来的线索")
                                    .font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            }
                            Spacer(minLength: 0)
                            if store.task(forLetter: letter.id)?.skippedAt != nil {
                                Text("已跳过").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            } else if store.task(forLetter: letter.id)?.expiredAt != nil {
                                Text("已结束").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            } else if !store.isDemo && store.current.highlightedLetterID != letter.id && !(store.current.readLetterIDs ?? []).contains(letter.id) {
                                Text("可主动查看").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            } else if (store.current.readLetterIDs ?? []).contains(letter.id) {
                                Text(store.isLetterResolved(letter.id) ? "已完成" : "已读").font(.caption).foregroundStyle(V6ProfileStyle.muted)
                            } else { Circle().fill(V6ProfileStyle.coral).frame(width: 8, height: 8) }
                        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 22))
                    }
                }
            }
        }.padding(24).background(V6ProfileStyle.paper, in: RoundedRectangle(cornerRadius: 24))
            .padding(.horizontal, 18).padding(.top, 40)
    }

}
