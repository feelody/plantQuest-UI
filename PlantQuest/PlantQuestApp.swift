//
//  PlantQuestApp.swift
//  PlantQuest
//
//  Created by Xie on 2026/7/23.
//

import PlantQuestIntegration
import SwiftUI

@main
struct PlantQuestApp: App {
    static let integratedContractVersion = PlantQuestIntegrationModule.contractVersion

    var body: some Scene {
        WindowGroup {
            V6AppRoot()
        }
    }
}
