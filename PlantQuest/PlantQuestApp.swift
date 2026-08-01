//
//  PlantQuestApp.swift
//  PlantQuest
//
//  Created by Xie on 2026/7/23.
//

import SwiftUI

@main
struct PlantQuestApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                // The visual system is intentionally paper-based. Until a complete
                // dark paper palette exists, keep cards, textures and text in one
                // coherent appearance instead of mixing dark surfaces with light paper.
                .preferredColorScheme(.light)
        }
    }
}
