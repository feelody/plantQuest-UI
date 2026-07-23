import SwiftUI

struct InvestigatorProgress: Equatable {
    static let experiencePerLevel = 180

    let totalExperience: Int

    var level: Int {
        max(1, totalExperience / Self.experiencePerLevel + 1)
    }

    var title: String {
        switch level {
        case 1:
            "见习观察员"
        case 2...3:
            "叶片侦探"
        case 4...6:
            "植物调查员"
        default:
            "校园博物家"
        }
    }

    var currentLevelExperience: Int {
        totalExperience % Self.experiencePerLevel
    }

    var nextLevelExperience: Int {
        Self.experiencePerLevel
    }

    var fractionToNextLevel: Double {
        Double(currentLevelExperience) / Double(nextLevelExperience)
    }

    var remainingExperience: Int {
        nextLevelExperience - currentLevelExperience
    }
}

extension AppState {
    var experiencePoints: Int {
        collectedEvidenceCount * 20
            + completedQuestCount * 120
            + discoveredPlantCount * 30
            + seasonalRevisitCount * 60
    }

    var investigatorProgress: InvestigatorProgress {
        InvestigatorProgress(totalExperience: experiencePoints)
    }
}

struct InvestigatorLevelCard: View {
    let progress: InvestigatorProgress

    var body: some View {
        HStack(spacing: PQSpacing.md) {
            ZStack {
                Circle()
                    .fill(PQColor.sunlight.opacity(0.35))
                    .frame(width: 74, height: 74)
                    .offset(y: 5)
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.30, green: 0.76, blue: 0.30), PQColor.forestSolid],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 72, height: 72)
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.55), lineWidth: 3)
                            .padding(6)
                    }
                Image(systemName: "leaf.fill")
                    .font(.title)
                    .foregroundStyle(.white)
                Text("\(progress.level)")
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(PQColor.ink)
                    .frame(width: 25, height: 25)
                    .background(PQColor.sunlight, in: Circle())
                    .offset(x: 27, y: 27)
            }

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("LV.\(progress.level)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(PQColor.terracotta)
                    Text(progress.title)
                        .font(.headline)
                        .foregroundStyle(PQColor.ink)
                }

                ProgressView(value: progress.fractionToNextLevel)
                    .tint(PQColor.terracotta)

                HStack {
                    Text("\(progress.currentLevelExperience) / \(progress.nextLevelExperience) XP")
                    Spacer()
                    Text("还差 \(progress.remainingExperience) XP")
                }
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(PQColor.mutedInk)
            }
        }
        .padding(PQSpacing.md)
        .background(
            LinearGradient(
                colors: [PQColor.sunlight.opacity(0.22), PQColor.sproutSurface.opacity(0.88)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .stroke(PQColor.forest.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: PQColor.forest.opacity(0.10), radius: 14, y: 7)
    }
}
