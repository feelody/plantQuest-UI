import SwiftUI
import UIKit

struct EvidenceReviewChoice: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
    let isBestMatch: Bool
}

struct EvidenceReviewConfiguration: Equatable {
    let title: String
    let subtitle: String
    let prompt: String
    let symbol: String
    let choices: [EvidenceReviewChoice]
}

enum EvidenceReviewConfigurationPolicy {
    static func configuration(for evidence: Evidence) -> EvidenceReviewConfiguration {
        switch evidence.id {
        case "underside":
            EvidenceReviewConfiguration(
                title: "核对叶片背面",
                subtitle: "放大查看叶脉交界和叶柄附近。",
                prompt: "照片中更接近哪一种情况？",
                symbol: "arrow.triangle.2.circlepath.camera",
                choices: [
                    EvidenceReviewChoice(
                        id: "clear",
                        title: "未发现明显虫卵或幼虫",
                        detail: "叶脉清楚，没有成群附着物。",
                        isBestMatch: true
                    ),
                    EvidenceReviewChoice(
                        id: "occupied",
                        title: "发现成群虫卵或幼虫",
                        detail: "叶脉附近存在成片、重复的附着物。",
                        isBestMatch: false
                    )
                ]
            )

        case "ground":
            EvidenceReviewConfiguration(
                title: "比较近地环境",
                subtitle: "同时看地面状态和受损叶片的位置。",
                prompt: "哪组环境线索与照片更吻合？",
                symbol: "drop.fill",
                choices: [
                    EvidenceReviewChoice(
                        id: "damp-low",
                        title: "地面湿润，损伤集中在低处",
                        detail: "土壤颜色较深，近地叶片受损更明显。",
                        isBestMatch: true
                    ),
                    EvidenceReviewChoice(
                        id: "dry-high",
                        title: "地面干燥，损伤集中在高处",
                        detail: "土壤松散发白，主要损伤位于树冠。",
                        isBestMatch: false
                    )
                ]
            )

        case "control":
            EvidenceReviewConfiguration(
                title: "对照两片叶子",
                subtitle: "比较叶脉、叶形和缺口之外的边缘。",
                prompt: "受损叶与完整叶说明了什么？",
                symbol: "square.on.square",
                choices: [
                    EvidenceReviewChoice(
                        id: "same-shape",
                        title: "基本叶形一致，缺口是后续损伤",
                        detail: "叶脉与完整边缘相近，差异集中在缺失部位。",
                        isBestMatch: true
                    ),
                    EvidenceReviewChoice(
                        id: "natural-shape",
                        title: "两片叶形不同，缺口是天然结构",
                        detail: "叶脉和完整边缘也存在系统性差异。",
                        isBestMatch: false
                    )
                ]
            )

        default:
            EvidenceReviewConfiguration(
                title: "复核这条证据",
                subtitle: evidence.instruction,
                prompt: "照片是否支持当前观察记录？",
                symbol: evidence.symbol,
                choices: [
                    EvidenceReviewChoice(
                        id: "matches",
                        title: "与观察记录一致",
                        detail: evidence.finding,
                        isBestMatch: true
                    ),
                    EvidenceReviewChoice(
                        id: "retake",
                        title: "细节不足，需要重新观察",
                        detail: "返回现场，调整距离或角度后再记录。",
                        isBestMatch: false
                    )
                ]
            )
        }
    }

    static func learningFeedback(
        for evidence: Evidence,
        choice: EvidenceReviewChoice
    ) -> String {
        switch evidence.id {
        case "underside":
            return choice.id == "clear"
                ? "没有看到虫卵或幼虫，只能降低部分昆虫正在此处活动的可能，不能单独证明是谁造成了缺口。"
                : "虫卵或幼虫是活动线索，但仍要确认它们与缺口是否在同一片叶、同一时间出现。"
        case "ground":
            return choice.id == "damp-low"
                ? "湿润、近地的环境适合软体动物活动；这是环境证据，需要与缺口轮廓一起使用。"
                : "干燥和高处损伤与软体动物的常见活动环境不太吻合，应继续比较昆虫或机械损伤。"
        case "control":
            return choice.id == "same-shape"
                ? "同株完整叶保留了植物原本的叶缘。差异只集中在缺口，说明损伤是后来发生的。"
                : "如果完整叶也重复出现同样缺刻，它可能是植物本来的叶缘，不能急着当作啃食。"
        default:
            return choice.isBestMatch
                ? "这条描述与照片较吻合。先把它作为观察保存，等到推理时再判断它支持哪种解释。"
                : "细节不足也是有效结果：科学观察允许说“不确定”，再决定是否补拍或保留疑问。"
        }
    }
}

struct EvidenceReviewView: View {
    let evidence: Evidence
    let photoPath: String?
    let onComplete: (EvidenceReviewChoice) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedChoiceID: String?

    private var configuration: EvidenceReviewConfiguration {
        EvidenceReviewConfigurationPolicy.configuration(for: evidence)
    }

    private var selectedChoice: EvidenceReviewChoice? {
        configuration.choices.first { $0.id == selectedChoiceID }
    }

    var body: some View {
        ZStack {
            PaperBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PlantQuestPageIntro(
                        title: configuration.title,
                        subtitle: configuration.subtitle,
                        symbol: configuration.symbol,
                        accent: PQColor.sky,
                        kicker: "证据复核"
                    )

                    InquiryProcessStrip(
                        currentStep: selectedChoice == nil ? 1 : 2,
                        labels: ["定位细节", "用话描述", "联系知识", "留待推理"]
                    )

                    evidencePhoto

                    VStack(alignment: .leading, spacing: 11) {
                        Text(configuration.prompt)
                            .font(.headline)
                            .foregroundStyle(PQColor.ink)

                        ForEach(configuration.choices) { choice in
                            choiceButton(choice)
                        }
                    }

                    if let selectedChoice {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("这条观察能说明什么？", systemImage: "lightbulb.fill")
                                .font(.subheadline.weight(.semibold))
                            Text(
                                EvidenceReviewConfigurationPolicy.learningFeedback(
                                    for: evidence,
                                    choice: selectedChoice
                                )
                            )
                            .font(.caption)
                            .foregroundStyle(PQColor.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                            Text("先保存描述，不在这里公布答案；下一步再与每个候选逐条比较。")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(PQColor.moss)
                        }
                        .foregroundStyle(PQColor.forest)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PQColor.sprout.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 112)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(.regularMaterial)
                .overlay(alignment: .bottom) {
                    Divider()
                        .overlay(PQColor.forest.opacity(0.10))
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                    .overlay(PQColor.forest.opacity(0.10))

                Button {
                    guard let selectedChoice else { return }
                    onComplete(selectedChoice)
                    dismiss()
                } label: {
                    Label("记录这项观察", systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .disabled(selectedChoice == nil)
                .opacity(selectedChoice == nil ? 0.48 : 1)
                .padding(.horizontal, PQLayout.screenPadding)
                .padding(.top, PQSpacing.sm)
                .padding(.bottom, 8)
            }
            .background(.regularMaterial)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: dismiss.callAsFunction) {
                Image(systemName: "chevron.left")
                    .font(.headline.bold())
                    .foregroundStyle(PQColor.forest)
                    .frame(width: 44, height: 44)
                    .background(PQColor.parchment, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("返回现场调查")

            VStack(alignment: .leading, spacing: 2) {
                Text("证据比较")
                    .font(.headline)
                    .foregroundStyle(PQColor.ink)
                Text(evidence.title)
                    .font(.caption)
                    .foregroundStyle(PQColor.mutedInk)
            }

            Spacer()
        }
    }

    private var evidencePhoto: some View {
        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: 26)
                .fill(PQColor.forestSolid)

            if
                let photoPath,
                let image = UIImage(contentsOfFile: photoPath)
            {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
            } else {
                VStack(spacing: 10) {
                    Image(systemName: evidence.symbol)
                        .font(.system(size: 52, weight: .light))
                    Text("没有可显示的照片")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white.opacity(0.82))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Label("证据照片", systemImage: "photo.fill")
                .font(.caption2.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.black.opacity(0.48), in: Capsule())
                .padding(12)
        }
        .frame(height: 300)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay {
            RoundedRectangle(cornerRadius: 26)
                .stroke(.white.opacity(0.62), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.16), radius: 18, y: 9)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(evidence.title)证据照片")
    }

    private func choiceButton(_ choice: EvidenceReviewChoice) -> some View {
        let isSelected = selectedChoiceID == choice.id

        return Button {
            withAnimation(PQMotion.selection) {
                selectedChoiceID = choice.id
            }
            HapticFeedback.selection()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)

                VStack(alignment: .leading, spacing: 4) {
                    Text(choice.title)
                        .font(.subheadline.bold())
                    Text(choice.detail)
                        .font(.caption)
                        .opacity(0.78)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Color.white : PQColor.ink)
            .padding(15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                isSelected
                    ? PQColor.forestSolid
                    : PQColor.parchment,
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(PQColor.forest.opacity(isSelected ? 0 : 0.12), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
