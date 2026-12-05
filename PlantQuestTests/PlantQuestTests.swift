import CoreGraphics
import Foundation
import Testing
import SwiftUI
import UIKit
@testable import PlantQuest

@MainActor
struct PlantQuestTests {
    @Test func stepBackSwipeRequiresRightwardIntentAndRejectsCancelledDrags() {
        #expect(V6BackSwipePolicy.shouldComplete(translation: .init(x: 100, y: 4), velocity: .zero, width: 393))
        #expect(V6BackSwipePolicy.shouldComplete(translation: .init(x: 24, y: 2), velocity: .init(x: 700, y: 0), width: 393))
        #expect(!V6BackSwipePolicy.shouldComplete(translation: .init(x: 24, y: 2), velocity: .zero, width: 393))
        #expect(!V6BackSwipePolicy.shouldComplete(translation: .init(x: -120, y: 2), velocity: .init(x: -500, y: 0), width: 393))
        #expect(!V6BackSwipePolicy.shouldComplete(translation: .init(x: 100, y: 130), velocity: .init(x: 700, y: 0), width: 393))
        #expect(!V6BackSwipePolicy.shouldComplete(translation: .init(x: 100, y: 0), velocity: .init(x: -200, y: 0), width: 393))
        #expect(!V6BackSwipePolicy.shouldComplete(translation: .init(x: 10, y: 0), velocity: .init(x: 900, y: 0), width: 393))
        #expect(V6BackSwipePolicy.shouldComplete(translation: .init(x: 81, y: 0), velocity: .zero, width: 320))
    }

    @Test func formalFirstGardenGuideFollowsSavedActionsAndFinishesAtGinkgoTwin() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        #expect(store.firstGardenGuideStep == .explore)
        #expect(store.finishGinkgoExample())
        #expect(store.firstGardenGuideStep == .dig)
        try store.dig(.init(column: 7, row: 7))
        #expect(store.firstGardenGuideStep == .dig)
        for row in 7...9 { for column in 7...9 {
            let cell = V6GardenCell(column: column, row: row)
            if !store.current.dugCells.contains(cell) { try store.dig(cell) }
        } }
        #expect(store.firstGardenGuideStep == .plant)
        #expect(store.current.points == 62)
        let resumed = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(resumed.firstGardenGuideStep == .plant)
        try resumed.placeFromBag(.ginkgo, at: .init(column: 7, row: 7))
        #expect(resumed.firstGardenGuideStep == .water)
        let plant = try #require(resumed.current.objects.first { $0.kind == .ginkgo })
        #expect(throws: V6GardenCommandError.self) { try resumed.care(for: UUID(), fertilize: false) }
        #expect(resumed.firstGardenGuideStep == .water)
        let now = Date.now
        try resumed.care(for: plant.id, fertilize: true, now: now)
        #expect(resumed.firstGardenGuideStep == .water)
        try resumed.care(for: plant.id, fertilize: false,
                         now: now.addingTimeInterval(V6ProgressionPolicy.careCooldowns[0] + 1))
        #expect(resumed.firstGardenGuideStep == .twin)
        resumed.completeFirstGardenGuide(archiveID: UUID())
        #expect(resumed.firstGardenGuideStep == .twin)
        let archive = try #require(resumed.current.archives.first { $0.species == "ginkgo" })
        resumed.completeFirstGardenGuide(archiveID: archive.id)
        #expect(resumed.firstGardenGuideStep == nil)
        #expect(V6ExperienceStore(defaults: defaults, saveURL: url).firstGardenGuideStep == nil)
        resumed.switchMode(to: .demo)
        #expect(resumed.firstGardenGuideStep == nil)
        resumed.switchMode(to: .demoTwo)
        #expect(resumed.firstGardenGuideStep == nil)
    }

    @Test func firstGardenGuideSupportsOldSavesWithoutRestartingExperiencedGardens() throws {
        let (_, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        var legacy = V6ExperienceSnapshot.formal
        legacy.didCompleteFirstGardenGuide = nil
        try JSONEncoder().encode(legacy).write(to: url, options: .atomic)
        let freshLegacy = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(freshLegacy.firstGardenGuideStep == .explore)
        freshLegacy.prepareFirstGardenGuide()
        #expect(freshLegacy.current.didCompleteFirstGardenGuide == false)
        #expect(V6ExperienceStore(defaults: defaults, saveURL: url).current.didCompleteFirstGardenGuide == false)
        legacy.earnedBadgeIDs = ["album-09"]
        try JSONEncoder().encode(legacy).write(to: url, options: .atomic)
        let experienced = V6ExperienceStore(defaults: defaults, saveURL: url)
        experienced.prepareFirstGardenGuide()
        #expect(experienced.firstGardenGuideStep == nil)
        #expect(experienced.current.didCompleteFirstGardenGuide == nil)
    }

    @Test func exampleRecognitionRequiresClearRetakenLeaf() async throws {
        let whole = V6RecognitionInput(photoID: UUID(), crop: CGRect(x: 0, y: 0, width: 1, height: 1))
        let leaf = V6RecognitionInput(photoID: UUID(), crop: CGRect(x: 0, y: 0, width: 1, height: 1))
        let first = try await V6ExampleRecognizer().recognize(photos: [whole], evidenceRound: 0)
        guard case .needsEvidence = first else {
            Issue.record("整株照片后应要求补拍叶片")
            return
        }
        let blurry = try await V6ExampleRecognizer().recognize(photos: [whole, leaf], evidenceRound: 1)
        #expect(blurry == .quality(.blurry, photoID: leaf.photoID))
        let retaken = try await V6ExampleRecognizer(leafPhotoWasRetaken: true)
            .recognize(photos: [whole, leaf], evidenceRound: 1)
        guard case .confirmed(let plant) = retaken else {
            Issue.record("重拍清楚叶片后应确认银杏")
            return
        }
        #expect(plant.species.speciesId == "ginkgo_biloba")
    }

    @Test func firstDigGuideAppearsAfterWelcomeEvenInDecoratedDemoGarden() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        #expect(!store.current.dugCells.isEmpty)
        #expect(!store.needsFirstDigGuide)
        store.finishGinkgoExample()
        #expect(store.needsFirstDigGuide)
        #expect(!store.hasPlantableGinkgoPlot)
        try store.dig(.init(column: 10, row: 7))
        #expect(!store.hasPlantableGinkgoPlot)
        for row in 7...9 { for column in 10...12 {
            let cell = V6GardenCell(column: column, row: row)
            if !store.current.dugCells.contains(cell) { try store.dig(cell) }
        } }
        #expect(store.hasPlantableGinkgoPlot)
        store.acknowledgeFirstDigGuide()
        #expect(!store.needsFirstDigGuide)
        try store.place(.ginkgo, at: .init(column: 10, row: 7))
        #expect(!store.hasPlantableGinkgoPlot)
    }

    @Test func leafComparisonUsesSavedDetailWithoutAddingAnotherEncounter() {
        let group = UUID()
        let capturedAt = Date.now
        var whole = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/whole.jpg", capturedAt: capturedAt)
        whole.recognitionGroupID = group
        whole.evidenceRound = 0
        var leaf = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/leaf.jpg", capturedAt: capturedAt.addingTimeInterval(1))
        leaf.recognitionGroupID = group
        leaf.evidenceRound = 1
        var archive = V6PlantArchive(species: "ginkgo", nickname: "校门银杏", isExample: false,
                                     isBoundToRealPlant: true, photos: [whole, leaf])
        #expect(archive.observationPhotos.count == 1)
        #expect(archive.detailPhoto(for: whole)?.id == leaf.id)
        #expect(archive.leafReferencePhoto?.id == leaf.id)
        var revisit = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/revisit.jpg", capturedAt: capturedAt.addingTimeInterval(2))
        revisit.isRevisit = true
        revisit.observedChange = "叶子还是绿色"
        archive.photos.append(revisit)
        #expect(archive.observationPhotos.count == 2)
        #expect(archive.leafReferencePhoto?.id == revisit.id)
    }

    @Test func careShowsEachActionRewardOnceAndStillHonorsDailyPointCap() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        let plant = try #require(store.current.objects.first { $0.kind == .cherry })
        let start = store.current.points
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        for fertilize in [false, true] {
            #expect(store.shouldPresentCareReward(fertilize: fertilize))
            try store.care(for: plant.id, fertilize: fertilize, now: now)
            #expect(store.pendingRewards.count == 1)
            #expect(store.pendingRewards.first?.points == 2)
            store.collectReward()
            #expect(!store.shouldPresentCareReward(fertilize: fertilize))
            try store.care(for: plant.id, fertilize: fertilize, now: now)
            #expect(store.pendingRewards.isEmpty)
        }
        #expect(store.current.points == start + 8)
        for _ in 0..<8 { try store.care(for: plant.id, fertilize: false, now: now) }
        #expect(store.current.points == start + 20)
        #expect(store.pendingRewards.isEmpty)
        let tomorrow = now.addingTimeInterval(24 * 3600)
        try store.care(for: plant.id, fertilize: true, now: tomorrow)
        #expect(store.current.points == start + 22)
        #expect(store.pendingRewards.isEmpty)
        store.switchMode(to: .demoTwo)
        #expect(store.shouldPresentCareReward(fertilize: false))
        store.switchMode(to: .demo)
        #expect(!store.shouldPresentCareReward(fertilize: false))
    }

    @Test func demoSceneMovesUpOneTileWithoutChangingGridRoundTrip() throws {
        let size = CGSize(width: 393, height: 852)
        let offset = V6GardenProjection.demoSceneOffset(in: size)
        #expect(offset == -24)
        let object = try #require(V6ExperienceSnapshot.demo.objects.first)
        let ground = V6GardenProjection.point(for: object, in: size)
        let displayed = CGPoint(x: ground.x, y: ground.y + offset)
        let local = CGPoint(x: displayed.x, y: displayed.y - offset)
        #expect(V6GardenProjection.anchor(at: local, kind: object.kind, in: size) == object.anchor)
    }

    @Test func demoGardenMatchesPageFiveAnchorsAndDoesNotOverlap() {
        let garden = V6ExperienceSnapshot.demo
        let expected: [(V6GardenObjectKind, Int, Int)] = [
            (.birdBath, 0, 3), (.birdStation, 1, 5), (.lamp, 4, 0),
            (.cherry, 3, 3), (.cherry, 6, 3), (.cherry, 3, 6),
            (.fountain, 6, 6), (.hydrangea, 12, 10),
            (.rose, 10, 12), (.rose, 14, 12), (.hydrangea, 12, 14)
        ]
        #expect(garden.objects.count == expected.count)
        for (kind, row, column) in expected {
            #expect(garden.objects.contains {
                $0.kind == kind && $0.anchor == .init(column: column, row: row)
            })
        }
        var occupied: Set<V6GardenCell> = []
        for object in garden.objects {
            #expect(object.occupiedCells.allSatisfy(V6ExperienceSnapshot.isValid))
            #expect(occupied.isDisjoint(with: object.occupiedCells))
            occupied.formUnion(object.occupiedCells)
            if object.kind.isPlant {
                #expect(object.growth == 100)
                #expect(object.occupiedCells.isSubset(of: garden.dugCells))
            }
        }
        #expect(garden.pavedCells?.count == 6)
    }

    @Test func demoGinkgoMaturesThroughPageSevenStagesAfterTwoOfEachCare() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        store.finishGinkgoExample()
        for row in 7...9 { for column in 10...12 {
            try store.dig(.init(column: column, row: row))
        } }
        try store.place(.ginkgo, at: .init(column: 10, row: 7))
        let id = try #require(store.current.objects.first { $0.kind == .ginkgo }?.id)
        #expect(store.current.objects.first { $0.id == id }?.growth == 0)
        let stages: [(Bool, Int)] = [(false, 20), (true, 40), (false, 65), (true, 100)]
        for (fertilize, growth) in stages {
            #expect(try store.care(for: id, fertilize: fertilize).growth == growth)
        }
        #expect(store.demoAutumnReady)
        #expect(store.hasUnreadLetters)
    }

    @Test func pageFiveSpritesKeepAuthoredCanvasSizeAndTransparentBackground() throws {
        let garden = V6ExperienceSnapshot.demo
        let sizes: [String: CGSize] = [
            "V6DemoCherrySmall": .init(width: 88, height: 99),
            "V6DemoCherry": .init(width: 100, height: 110),
            "V6DemoHydrangea": .init(width: 72, height: 63),
            "V6DemoRose": .init(width: 72, height: 64)
        ]
        for object in garden.objects {
            guard let name = object.sceneArtwork else { continue }
            #expect(V6GardenArtworkGeometry.forObject(object).size == sizes[name])
            let image = try #require(UIImage(named: object.artworkAsset)?.cgImage)
            #expect([CGImageAlphaInfo.first, .last, .premultipliedFirst, .premultipliedLast]
                .contains(image.alphaInfo))
            var corner = [UInt8](repeating: 255, count: 4)
            corner.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: 1, height: 1,
                                        bitsPerComponent: 8, bytesPerRow: 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: -CGFloat(image.height - 1),
                                               width: CGFloat(image.width), height: CGFloat(image.height)))
            }
            #expect(corner[3] == 0)
        }
    }

    @Test func sunflowerSpritesStayTransparentAcrossGrowthAndRecovery() throws {
        let names = [0, 20, 40, 100].map { V6GardenObjectKind.sunflower.imageName(for: $0) }
            + ["V6DemoTwoSunflowerWilted", "V6DemoTwoSunflowerHealthy"]
        for name in names {
            let image = try #require(UIImage(named: name)?.cgImage)
            var corner = [UInt8](repeating: 255, count: 4)
            corner.withUnsafeMutableBytes { buffer in
                let context = CGContext(data: buffer.baseAddress, width: 1, height: 1,
                                        bitsPerComponent: 8, bytesPerRow: 4,
                                        space: CGColorSpaceCreateDeviceRGB(),
                                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.draw(image, in: CGRect(x: 0, y: -CGFloat(image.height - 1),
                                               width: CGFloat(image.width), height: CGFloat(image.height)))
            }
            #expect(corner[3] == 0, "向日葵应保持透明底：\(name)")
        }
    }

    @Test func wholePlantAndLeafPhotosCountAsOneObservation() {
        let group = UUID()
        var whole = V6ObservationPhoto(origin: .example, imagePath: "whole")
        whole.recognitionGroupID = group
        var leaf = V6ObservationPhoto(origin: .example, imagePath: "leaf")
        leaf.recognitionGroupID = group
        var revisit = V6ObservationPhoto(origin: .example, imagePath: "revisit")
        revisit.isRevisit = true
        let archive = V6PlantArchive(species: "ginkgo", nickname: "银杏",
                                     isExample: true, isBoundToRealPlant: false,
                                     photos: [whole, leaf, revisit])
        #expect(archive.observationPhotos.count == 2)
        #expect(archive.observationPhotos.last?.id == revisit.id)
    }

    @Test func gardenFootprintsMatchFigmaPagesSixAndSeven() {
        let expected: [(V6GardenObjectKind, Int)] = [
            (.ginkgo, 3), (.cherry, 3), (.maple, 3), (.camphor, 3),
            (.hydrangea, 2), (.rose, 2), (.sunflower, 1), (.dandelion, 1),
            (.bench, 3), (.flowerbox, 3), (.lamp, 2), (.stool, 1),
            (.observationDesk, 3), (.birdBath, 2), (.toolRack, 3),
            (.sign, 1), (.trellis, 3), (.fountain, 4), (.swing, 4),
            (.well, 3), (.birdStation, 2)
        ]
        #expect(expected.count == V6GardenObjectKind.allCases.count)
        for (kind, side) in expected {
            #expect(kind.footprint.columns == side, "\(kind.title) columns")
            #expect(kind.footprint.rows == side, "\(kind.title) rows")
        }
    }

    @Test func confirmedGinkgoCreatesSeparateSpecimenAndRewardsOnlyOnce() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let examplePhotos = [V6ObservationPhoto(origin: .example, imagePath: "V6GinkgoExampleWhole"),
                             V6ObservationPhoto(origin: .example, imagePath: "V6GinkgoExampleLeaf")]
        #expect(store.finishGinkgoExample(photos: examplePhotos))
        let archiveID = try #require(store.current.archives.first?.id)
        let result = V6ConfirmedPlant(species: V6ExampleRecognizer.species, score: 0.99,
                                      modelVersion: "model-species-v3.0.0", evidence: ["叶片区域"])
        let real = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/real-ginkgo.jpg")
        try store.savePendingPhotos([real])
        let receipt = try store.confirmRealPlant(result, photos: [real])
        #expect(receipt.archiveID != archiveID)
        #expect(receipt.rewardedSeed == .ginkgo)
        #expect(store.current.archives.count == 2)
        #expect(store.current.archives.first?.photos.count == 2)
        #expect(store.current.archives.last?.photos.count == 1)
        #expect(store.current.pendingPhotos.isEmpty)
        #expect(store.current.inventory[.ginkgo] == 2)
        _ = try store.confirmRealPlant(result, photos: [real])
        #expect(store.current.inventory[.ginkgo] == 2)
        #expect(store.current.archives.count == 2)
        #expect(store.displayedBadgeIDs.contains("album-01"))
    }

    @Test func twoRealPlantsOfSameSpeciesHaveDifferentArchiveIDs() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let result = V6ConfirmedPlant(species: V6ExampleRecognizer.species, score: 0.99,
                                      modelVersion: "v3", evidence: [])
        let first = try store.confirmRealPlant(result, photos: [.init(origin: .camera, imagePath: "/tmp/first.jpg")])
        let second = try store.confirmRealPlant(result, photos: [.init(origin: .camera, imagePath: "/tmp/second.jpg")])
        #expect(first.archiveID != second.archiveID)
        #expect(store.current.archives.count == 2)
        #expect(first.rewardedSeed == .ginkgo)
        #expect(second.rewardedSeed == nil)
    }

    @Test func undesignedModelSpeciesKeepsArchiveWithoutBookEntryOrSeed() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let species = V6SpeciesLabel(speciesId: "koelreuteria_paniculata", chineseName: "栾树",
                                     scientificName: "Koelreuteria paniculata", traitsToCheck: [])
        let result = V6ConfirmedPlant(species: species, score: 0.99, modelVersion: "v3", evidence: [])
        let inventory = store.current.inventory
        let receipt = try store.confirmRealPlant(result, photos: [.init(origin: .library, imagePath: "/tmp/tree.jpg")])
        #expect(receipt.rewardedSeed == nil)
        #expect(store.current.inventory == inventory)
        #expect(store.current.archives.first?.species == nil)
        #expect(store.current.archives.first?.recognition?.species == species)
        #expect(store.current.archives.first?.isBoundToRealPlant == true)
    }

    @Test func modelConfirmationInDemoNeverChangesFormalProgressOrOtherBadges() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let formal = try encoder.encode(store.formal)
        store.switchMode(to: .demo)
        let displayed = store.displayedBadgeIDs
        let result = V6ConfirmedPlant(species: V6ExampleRecognizer.species, score: 0.99,
                                      modelVersion: "v3", evidence: [])
        _ = try store.confirmRealPlant(result, photos: [.init(origin: .camera, imagePath: "/tmp/demo-tree.jpg")])
        #expect(store.displayedBadgeIDs == displayed)
        #expect(try encoder.encode(store.formal) == formal)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.formal.archives.isEmpty)
    }

    @Test func thirdDistinctGardenDecorationUnlocksOrganizerBadge() throws {
        let (_, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        var snapshot = V6ExperienceSnapshot.formal
        snapshot.inventory = [.stool: 1, .sign: 1, .lamp: 1]
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        let store = V6ExperienceStore(defaults: defaults, saveURL: url)
        try store.place(.stool, at: .init(column: 7, row: 7))
        try store.placeFromBag(.sign, at: .init(column: 10, row: 7))
        #expect(!store.displayedBadgeIDs.contains("album-32"))
        try store.place(.lamp, at: .init(column: 8, row: 10))
        #expect(store.displayedBadgeIDs.contains("album-32"))
    }

    @Test func everyFigmaCompanionCrownHasTransparentArtworkAndRealSpeciesUnlocksOnlyItsVariant() throws {
        #expect(V6CompanionCrown.allCases.count == 25)
        for crown in V6CompanionCrown.allCases {
            #expect(UIImage(named: crown.asset) != nil, "Missing crown artwork: \(crown.asset)")
        }
        let (empty, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        empty.finishGinkgoExample()
        #expect(!empty.canWearCrown(.ginkgo))
        #expect(!empty.canWearCrown(.cherry))
        var snapshot = V6ExperienceSnapshot.formal
        snapshot.archives = [V6PlantArchive(species: "cherry", nickname: "我的樱花",
                                            isExample: false, isBoundToRealPlant: true,
                                            photos: [.init(origin: .camera, imagePath: "/tmp/cherry.jpg")])]
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        let confirmed = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(confirmed.canWearCrown(.cherry))
        #expect(!confirmed.canWearCrown(.camphor))
        confirmed.switchMode(to: .demo)
        #expect(confirmed.canWearCrown(.camphor))
        #expect(!confirmed.formal.archives.contains { $0.species == "camphor" })
    }

    @Test func naturalGrowthUnlocksFormalBadgesWithoutAwardingPassiveExperience() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        for row in 6...9 { for column in 6...9 { try store.dig(.init(column: column, row: row)) } }
        try store.place(.ginkgo, at: .init(column: 6, row: 6))
        let plant = try #require(store.current.objects.first)
        let now = Date.now
        try store.care(for: plant.id, fertilize: false, now: now)
        #expect(store.displayedBadgeIDs.contains("album-09"))
        #expect(!store.shouldPresentCareReward(fertilize: false))
        #expect(store.shouldPresentCareReward(fertilize: true))
        #expect(throws: V6GardenCommandError.cooldown) {
            try store.care(for: plant.id, fertilize: true, now: now)
        }
        #expect(store.shouldPresentCareReward(fertilize: true))
        let experience = store.current.totalExperience
        try store.refreshGrowth(now: now.addingTimeInterval(8 * 3600))
        #expect(store.displayedBadgeIDs.contains("album-06"))
        try store.refreshGrowth(now: now.addingTimeInterval(48 * 3600))
        #expect(store.current.objects.first?.growth == 100)
        #expect(store.displayedBadgeIDs.contains("album-19"))
        #expect(store.displayedBadgeIDs.contains("album-24"))
        #expect(store.current.totalExperience > experience)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.objects.first?.growth == 100)
        #expect(reopened.displayedBadgeDates["album-19"] != nil)
        #expect(!reopened.shouldPresentCareReward(fertilize: false))
    }

    @Test func experienceUnlocksBirdStationOnceAndDoesNotSpendAsPoints() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        #expect(store.current.level == 2)
        #expect(store.current.totalExperience == 25)
        #expect(store.current.points == 80)
        #expect(store.pendingRewards.first?.points == 80)
        #expect(store.pendingRewards.first?.experience == 25)
        #expect(store.pendingRewards.first?.lines.map(\.title) == ["完成探索", "获得欢迎徽章"])
        #expect(store.pendingRewards.first?.badgeIDs == ["album-33"])
        let welcomeReceiptID = store.pendingRewards.first?.id
        store.finishGinkgoExample()
        #expect(store.current.points == 80)
        #expect(store.pendingRewards.count == 1)
        #expect(store.pendingRewards.first?.id == welcomeReceiptID)
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/ginkgo.jpg"))
        let archive = try #require(store.current.archives.first)
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/revisit.jpg")
        try store.saveRevisit(photo, archiveID: archive.id, note: "新叶", change: "有变化")
        try store.saveRevisit(photo, archiveID: archive.id, note: "新叶", change: "有变化")
        #expect(store.current.totalExperience == 65)
        #expect(store.current.level == 3)
        for index in 0..<14 {
            try store.saveRevisit(.init(origin: .camera, imagePath: "/tmp/revisit-\(index).jpg"),
                                  archiveID: archive.id, note: "", change: "待观察")
        }
        #expect(store.current.level == 6)
        #expect(store.current.totalExperience == 345)
        #expect(store.current.inventory[.birdStation] == 1)
        #expect(store.current.points == 750)
        try store.saveRevisit(.init(origin: .camera, imagePath: "/tmp/again.jpg"),
                              archiveID: archive.id, note: "", change: "待观察")
        #expect(store.current.inventory[.birdStation] == 1)
        #expect(store.acknowledgeBirdUnlock())
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.totalExperience == 365)
        #expect(reopened.current.didAcknowledgeBirdUnlock == true)
        reopened.switchMode(to: .demo)
        #expect(reopened.current.level == 5)
        #expect(reopened.current.points == 99_999)
        #expect(reopened.formal.totalExperience == 365)
    }

    @Test func demoCareHasNoDailyLimitAndPlantRetrievalKeepsProgress() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        try store.buy(.dandelion)
        let cell = V6GardenCell(column: 12, row: 8)
        try store.dig(cell)
        try store.place(.dandelion, at: cell)
        let plant = try #require(store.current.objects.first { $0.kind == .dandelion })
        let now = Calendar.current.startOfDay(for: .now).addingTimeInterval(12 * 3600)
        let water = try store.care(for: plant.id, fertilize: false, now: now)
        #expect(water.growth - water.previousGrowth == 4)
        #expect(water.nextCareAt == nil)
        #expect(!store.demo.earnedBadgeIDs.contains("album-09"))
        let experience = store.current.totalExperience
        let fertilizer = try store.care(for: plant.id, fertilize: true, now: now)
        #expect(store.current.totalExperience == experience)
        #expect(fertilizer.growth - fertilizer.previousGrowth == 6)
        #expect(fertilizer.nextCareAt == nil)
        _ = try store.care(for: plant.id, fertilize: false, now: now)
        let growth = store.current.objects.first { $0.id == plant.id }?.growth
        let afterCare = store.current.totalExperience
        try store.retrieve(plant.id)
        try store.placeFromBag(.dandelion, at: cell)
        #expect(store.current.objects.first { $0.kind == .dandelion }?.id == plant.id)
        #expect(store.current.objects.first { $0.kind == .dandelion }?.growth == growth)
        #expect(store.current.totalExperience == afterCare)
        let tomorrow = now.addingTimeInterval(24 * 3600)
        #expect(try store.care(for: plant.id, fertilize: false, now: tomorrow).nextCareAt == nil)
    }

    @Test func unattendedGrowthPausesAfter48HoursAndResumesWithoutOfflineCatchUp() {
        let planted = Date(timeIntervalSince1970: 1_800_000_000)
        var plant = V6GardenObject(kind: .ginkgo, anchor: .init(column: 7, row: 7))
        plant.plantedAt = planted
        plant.growthUpdatedAt = planted
        plant.advanceGrowth(to: planted.addingTimeInterval(24 * 3600))
        #expect((48...50).contains(plant.growth))
        plant.advanceGrowth(to: planted.addingTimeInterval(48 * 3600))
        let stopped = plant.growth
        let returned = planted.addingTimeInterval(96 * 3600)
        plant.advanceGrowth(to: returned)
        #expect(plant.growth == stopped)
        #expect(plant.careState(at: returned) == .paused)
        plant.lastCareAt = returned
        plant.advanceGrowth(to: returned.addingTimeInterval(3600))
        #expect(plant.growth == 100)
        #expect(plant.careState(at: returned.addingTimeInterval(3600)) == .mature)
    }

    @Test func failedExplorationSaveCannotAdvanceRewardsAndPendingRetriesAreIdempotent() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        // A file where a parent directory is expected provides a deterministic
        // write failure without changing system permissions or storage.
        try Data([0]).write(to: directory)
        let store = V6ExperienceStore(saveURL: directory.appendingPathComponent("formal.json"))
        #expect(!store.finishGinkgoExample())
        #expect(!store.current.didCompleteGinkgoExample)
        #expect(store.current.archives.isEmpty)
        #expect(store.current.inventory.isEmpty)
        #expect(store.feedback?.contains("保存失败") == true)
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/failed.jpg")
        #expect(!store.savePendingPhoto(photo))
        #expect(!store.confirmRealGinkgo(photo))
        #expect(store.current.pendingPhotos.isEmpty)
        #expect(!store.current.didRewardFirstRealGinkgo)
        store.switchMode(to: .demo)
        #expect(store.savePendingPhoto(photo))
        #expect(store.savePendingPhoto(photo))
        #expect(store.current.pendingPhotos.count == 1)
        #expect(!store.confirmRealGinkgo(.init(origin: .example, imagePath: "V6GinkgoExamplePhoto")))
    }

    @Test func fencesSnapToVerticesAndPreserveConnectionsAcrossModes() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let size = CGSize(width: 393, height: 852)
        let start = V6GardenVertex(column: 6, row: 6)
        #expect(V6GardenProjection.vertex(at: V6GardenProjection.point(forVertex: start, in: size), in: size) == start)
        let straight = V6FencePiece(kind: .straight, start: start)
        try store.putFence(straight)
        let gate = V6FencePiece(kind: .gate, start: start.offset(column: 2))
        try store.putFence(gate)
        #expect(straight.endpoints.last == gate.start)
        #expect(store.current.dugCells.isEmpty)
        #expect(store.current.points == 0)
        #expect(throws: V6GardenCommandError.self) {
            try store.putFence(.init(kind: .corner, start: start.offset(column: 1)))
        }
        #expect(store.current.fences?.count == 2)
        var moved = straight
        moved.start = start.offset(row: 3)
        moved.axis = .row
        try store.putFence(moved)
        #expect(store.current.fences?.count == 2)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.fences == store.current.fences)
        store.switchMode(to: .demo)
        try store.putFence(.init(kind: .corner, start: start))
        #expect(store.current.fences?.first?.edges.count == 4)
        #expect(store.formal.fences?.count == 2)
        try store.removeFence(store.current.fences![0].id)
        #expect(store.current.fences?.isEmpty == true)
        #expect(store.formal.fences?.count == 2)
    }

    @Test func lettersAndRevisitsPersistWithoutTreatingExampleOrLibraryAsOnsite() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        #expect(store.letters.isEmpty)
        let archiveID = store.current.archives[0].id
        #expect(throws: V6GardenCommandError.self) {
            try store.saveRevisit(.init(origin: .camera, imagePath: "/tmp/too-early.jpg"),
                                  archiveID: archiveID, note: "", change: "待观察")
        }
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/first-real.jpg"))
        let letter = try #require(store.letters.first)
        #expect(store.hasUnreadLetters)
        try store.readLetter(letter.id)
        #expect(!store.hasUnreadLetters)
        #expect(!store.displayedBadgeIDs.contains("album-04"))
        try store.saveRevisit(.init(origin: .library, imagePath: "/tmp/library.jpg"),
                              archiveID: archiveID, note: "从相册补充", change: "待观察")
        #expect(!store.displayedBadgeIDs.contains("album-05"))
        #expect(store.current.archives[0].photos.last?.isRevisit == false)
        try store.saveRevisit(.init(origin: .camera, imagePath: "/tmp/revisit.jpg"),
                              archiveID: archiveID, note: "  叶尖有一点黄色  ", change: "有变化")
        #expect(store.displayedBadgeIDs.contains("album-05"))
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.archives[0].photos.last?.observationNote == "叶尖有一点黄色")
        #expect(reopened.current.archives[0].photos.last?.isRevisit == true)
        #expect(reopened.current.readLetterIDs?.contains(letter.id) == true)
        #expect(reopened.letters.first?.id == letter.id)
        #expect(!reopened.hasUnreadLetters)
        store.switchMode(to: .demo)
        store.finishGinkgoExample()
        #expect(store.letters.isEmpty)
        for row in 7...9 { for column in 10...12 {
            try store.dig(.init(column: column, row: row))
        } }
        try store.place(.ginkgo, at: .init(column: 10, row: 7))
        let demoGinkgo = try #require(store.current.objects.first { $0.kind == .ginkgo })
        _ = try store.care(for: demoGinkgo.id, fertilize: false)
        _ = try store.care(for: demoGinkgo.id, fertilize: false)
        _ = try store.care(for: demoGinkgo.id, fertilize: true)
        #expect(store.letters.isEmpty)
        _ = try store.care(for: demoGinkgo.id, fertilize: true)
        #expect(store.demoAutumnReady)
        let demoLetter = try #require(store.letters.first)
        try store.readLetter(demoLetter.id)
        #expect(store.demoAutumnLetterRead)
        #expect(store.displayedBadgeIDs.count == 13)
        #expect(store.formal.readLetterIDs?.contains(demoLetter.id) != true)
        let points = store.current.points
        let experience = store.current.totalExperience
        try store.saveRevisit(.init(origin: .example, imagePath: "V6GinkgoExamplePhoto"),
                              archiveID: store.current.archives[0].id,
                              note: "叶片变黄", change: "有变化")
        #expect(store.current.points == points + 40)
        #expect(store.current.totalExperience == experience + 20)
        #expect(!store.hasUnreadLetters)
    }

    @Test func avatarSourcesStaySeparateAndDoNotPersistAcrossLaunches() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.chooseAvatar(.preset(.wheat))
        store.switchMode(to: .demo)
        store.chooseAvatar(.companion)
        store.wearCrown(.ginkgo)
        #expect(store.companionCrown == .ginkgo)
        store.switchMode(to: .formal)
        if case .preset(let avatar) = store.selectedAvatar { #expect(avatar == .wheat) }
        else { Issue.record("Demo avatar leaked into formal mode") }
        #expect(store.companionCrown == .sprout)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        if case .preset(let avatar) = reopened.selectedAvatar { #expect(avatar == .sprout) }
        else { Issue.record("Session avatar persisted unexpectedly") }
    }

    @Test func avatarCropNeverExposesEmptyEdgesForPortraitOrLandscapePhotos() {
        for imageSize in [CGSize(width: 400, height: 1200), CGSize(width: 1200, height: 400)] {
            for zoom in [CGFloat(1), CGFloat(2.5), CGFloat(4)] {
                for offset in [CGSize(width: -9999, height: 9999), CGSize(width: 9999, height: -9999)] {
                    let transform = V6AvatarCropTransform(imageSize: imageSize, side: 329, zoom: zoom, offset: offset)
                    #expect(transform.drawRect.contains(CGRect(x: 0, y: 0, width: 329, height: 329)))
                }
            }
        }
    }

    @Test func birdArtworkUsesDesignersUpdatedPageSixPosition() {
        let object = V6GardenObject(kind: .birdStation, anchor: .init(column: 4, row: 8))
        let geometry = V6GardenArtworkGeometry.forObject(object)
        #expect(abs(geometry.size.width - 170 * 48 / 72.8) < 0.001)
        #expect(abs(geometry.size.height - 177.5 * 48 / 72.8) < 0.001)
        #expect(abs(geometry.offset.width - 7 * 48 / 72.8) < 0.001)
        #expect(abs(geometry.offset.height - (-14.05 * 48 / 72.8)) < 0.001)
    }

    @Test func furnitureUsesPageSixArtworkEvenWithSavedDemoOverrides() throws {
        let furniture = V6GardenObjectKind.allCases.filter { !$0.isPlant }
        for kind in furniture {
            var object = V6GardenObject(kind: kind, anchor: .init(column: 6, row: 6))
            let geometry = V6GardenArtworkGeometry.forObject(object)
            object.sceneArtwork = "V6DemoFountain"
            #expect(object.artworkAsset == kind.imageName(for: 0))
            #expect(V6GardenArtworkGeometry.forObject(object).size == geometry.size)
            #expect(V6GardenArtworkGeometry.forObject(object).offset == geometry.offset)
            let image = try #require(UIImage(named: object.artworkAsset)?.cgImage)
            #expect([CGImageAlphaInfo.first, .last, .premultipliedFirst, .premultipliedLast].contains(image.alphaInfo))
        }
        let fountain = V6GardenObject(kind: .fountain, anchor: .init(column: 6, row: 6))
        let art = V6GardenArtworkGeometry.forObject(fountain)
        #expect(abs(art.size.width - 249.6 * 48 / 72.8) < 0.001)
        #expect(art.size.width < CGFloat(fountain.kind.footprint.columns) * 48)
        // Page 6's canvas bottom coincides with the front tip of its four-cell ground.
        #expect(abs(art.offset.height + art.size.height / 2 - 48) < 0.001)
    }

    @Test func transparentArtworkDoesNotBlockNeighbouringObjectTaps() {
        let mask = V6GardenArtworkHitShape(asset: "GardenFurnitureFountain").path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        #expect(!mask.isEmpty)
        #expect(!mask.contains(CGPoint(x: 1, y: 1)))
        #expect(mask.contains(CGPoint(x: 50, y: 75)))
    }

    private func makeStore() -> (V6ExperienceStore, UserDefaults, String, URL) {
        let suite = "PlantQuestV6Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PlantQuestV6Tests-\(UUID().uuidString).json")
        return (V6ExperienceStore(defaults: defaults, saveURL: url, photoDirectory: url.deletingPathExtension()), defaults, suite, url)
    }

    @Test func formalAndDemoProgressStayIsolated() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }

        store.finishGinkgoExample()
        #expect(store.formal.archives.count == 1)
        #expect(store.formal.inventory[.ginkgo] == 1)

        store.switchMode(to: .demo)
        #expect(store.demo.archives.isEmpty)
        store.finishGinkgoExample()
        #expect(store.demo.archives.count == 1)
        #expect(store.formal.archives.count == 1)
        #expect(store.displayedBadgeIDs.count == 13)
        #expect(store.displayedBadgeIDs.contains("album-33"))
        #expect(!store.formal.earnedBadgeIDs.contains("album-01"))
    }

    @Test func demoResetsAfterNewStoreWhileFormalPersists() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.switchMode(to: .demo)
        store.finishGinkgoExample()

        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.formal.didCompleteGinkgoExample)
        #expect(!reopened.demo.didCompleteGinkgoExample)
        #expect(reopened.demo.archives.isEmpty)
    }

    @Test func gardenNameIsEditableAndIsolatedByMode() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        #expect(store.current.displayedGardenName == "小禾的小院")
        store.renameGarden("  银杏小院  ")
        #expect(store.current.displayedGardenName == "银杏小院")

        store.switchMode(to: .demo)
        #expect(store.current.displayedGardenName == "小禾的小院")
        store.renameGarden("演示花园")
        #expect(store.current.displayedGardenName == "演示花园")
        #expect(store.formal.displayedGardenName == "银杏小院")

        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.formal.displayedGardenName == "银杏小院")
        #expect(reopened.demo.displayedGardenName == "小禾的小院")
    }

    @Test func firstRealGinkgoReusesExampleArchiveAndRewardsOnce() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        #expect(store.current.archives[0].locationHint == "示例位置 · 校门右侧")
        #expect(store.current.archives[0].photos[0].imagePath == "V6GinkgoExamplePhoto")
        let first = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/real-ginkgo-1.jpg")
        store.savePendingPhoto(first)
        #expect(store.current.inventory[.ginkgo] == 1)
        store.confirmRealGinkgo(first)
        #expect(store.current.inventory[.ginkgo] == 2)
        #expect(store.current.archives.count == 1)
        #expect(store.current.archives[0].photos.count == 2)
        #expect(store.current.archives[0].photos[0].origin == .example)
        #expect(store.current.archives[0].isBoundToRealPlant)
        #expect(store.current.archives[0].locationHint == nil)
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/real-ginkgo-2.jpg"))
        #expect(store.current.inventory[.ginkgo] == 2)
        #expect(!store.displayedBadgeIDs.contains("album-05"))
    }

    @Test func seedPlacementReservesFullFootprint() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        for row in 7...9 {
            for column in 7...9 { try store.dig(.init(column: column, row: row)) }
        }
        try store.place(.ginkgo, at: .init(column: 7, row: 7))
        #expect(store.current.objects[0].occupiedCells.count == 9)
        #expect(store.current.inventory[.ginkgo] == 0)
        #expect(store.displayedBadgeIDs.contains("album-03"))
    }

    @Test func freshGardenAllowsFirstDigAtFormerStarterCell() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        let cell = V6GardenCell(column: 7, row: 7)
        #expect(store.current.dugCells.isEmpty)
        try store.dig(cell)
        #expect(store.current.dugCells.contains(cell))
        #expect(store.current.points == 78)
    }

    @Test func gardenAllowsNonAdjacentDig() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        let first = V6GardenCell(column: 7, row: 7)
        let distant = V6GardenCell(column: 12, row: 12)
        try store.dig(first)
        try store.dig(distant)
        #expect(store.current.dugCells == [first, distant])
        #expect(store.current.points == 76)
    }

    @Test func shopSeedRequiresRealConfirmationAndExchangeIsAtomic() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        #expect(!store.isShopItemUnlocked(.ginkgo))
        #expect(throws: V6GardenCommandError.self) { try store.buy(.ginkgo) }
        #expect(store.current.points == 80)
        #expect(store.current.inventory[.ginkgo] == 1)
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/ginkgo-confirmed.jpg"))
        try store.buy(.ginkgo)
        #expect(store.current.points == 80)
        #expect(store.current.inventory[.ginkgo] == 3)
        #expect(store.current.archives.count == 1)
    }

    @Test func pendingPhotoAndBadgeStateStayInSelectedMode() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        let formalBadgeDate = store.formal.earnedBadgeDates["album-33"]
        store.savePendingPhoto(.init(origin: .camera, imagePath: "/tmp/formal-photo.jpg"))

        store.switchMode(to: .demo)
        #expect(store.current.pendingPhotos.isEmpty)
        #expect(store.displayedBadgeIDs.count == 12)
        store.finishGinkgoExample()
        #expect(store.demo.earnedBadgeIDs == ["album-33"])
        #expect(store.formal.earnedBadgeDates["album-33"] == formalBadgeDate)
        #expect(store.formal.pendingPhotos.count == 1)
    }

    @Test func badgeWallPersistsOnlyForFormalGarden() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        let formalPlacement = V6BadgeWallPlacement(badgeID: "album-33", x: 0.4, y: 0.5)
        store.saveBadgeWall([formalPlacement, formalPlacement,
                             .init(badgeID: "album-32", x: 0.6, y: 0.6)])
        #expect(store.displayedBadgeWall == [formalPlacement])

        store.switchMode(to: .demo)
        #expect(store.displayedBadgeWall.count == 5)
        store.saveBadgeWall([.init(badgeID: "album-02", x: 0.6, y: 0.6)])
        #expect(store.displayedBadgeWall.map(\.badgeID) == ["album-02"])

        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.mode == .formal)
        #expect(reopened.displayedBadgeWall == [formalPlacement])
        reopened.switchMode(to: .formal)
        #expect(reopened.displayedBadgeWall == [formalPlacement])
    }

    @Test func furnitureCellCannotBeDug() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        try store.buy(.bench)
        let benchCell = V6GardenCell(column: 10, row: 8)
        try store.place(.bench, at: benchCell)
        #expect(throws: V6GardenCommandError.self) {
            try store.dig(benchCell)
        }
    }

    @Test func placingFurnitureFromBagOnlyChargesForSuccessfulPlacement() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        let initialPoints = store.current.points
        let cell = V6GardenCell(column: 10, row: 8)
        #expect(throws: V6GardenCommandError.self) { try store.placeFromBag(.bench, at: cell) }
        #expect(store.current.points == initialPoints)
        try store.buy(.bench)
        let dragID = UUID()
        try store.placeFromBag(.bench, at: cell, id: dragID)
        #expect(store.current.objects.first?.id == dragID)
        #expect(store.current.points == initialPoints - V6GardenObjectKind.bench.pointCost)
        #expect(store.current.objects.count == 1)
        #expect(throws: V6GardenCommandError.self) {
            try store.placeFromBag(.bench, at: cell)
        }
        #expect(store.current.points == initialPoints - V6GardenObjectKind.bench.pointCost)
        #expect(store.current.objects.count == 1)
    }

    @Test func pendingPhotoKeepsCropForLaterRecognition() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let crop = V6CropRect(CGRect(x: 0.2, y: 0.1, width: 0.6, height: 0.7))
        store.savePendingPhoto(.init(origin: .camera, imagePath: "/tmp/pending.jpg", cropRect: crop))
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.pendingPhotos.first?.cropRect == crop)
    }
    @Test func moveProjectionPreservesGrabOffsetAndAuthoredFootprint() {
        let size = CGSize(width: 393, height: 852)
        #expect(V6GardenProjection.point(for: .init(column: 2, row: 0), in: size) == CGPoint(x: 244, y: 346))
        #expect(V6ExperienceSnapshot.validColumnRanges.reduce(0) { $0 + $1.count } == 155)
        for kind in V6GardenObjectKind.allCases {
            let object = V6GardenObject(kind: kind, anchor: .init(column: 7, row: 7))
            #expect(V6GardenProjection.moveAnchor(for: object, translation: .zero, in: size) == object.anchor)
            #expect(V6GardenProjection.moveAnchor(for: object, translation: CGSize(width: 48, height: 24), in: size)
                    == V6GardenCell(column: 9, row: 7))
        }
    }

    @Test func markedGardenEdgeCellsCanBeDugAndUseTheSameTapCoordinates() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        let size = CGSize(width: 393, height: 852)
        for cell in [V6GardenCell(column: 6, row: 12), V6GardenCell(column: 12, row: 6)] {
            #expect(V6ExperienceSnapshot.isValid(cell))
            let center = V6GardenProjection.point(for: cell, in: size)
            #expect(V6GardenProjection.cell(at: center, in: size) == cell)
            try store.dig(cell)
            #expect(store.current.dugCells.contains(cell))
        }
        #expect(store.current.points == 99_995)
        #expect(!V6ExperienceSnapshot.isValid(.init(column: 5, row: 12)))
        #expect(!V6ExperienceSnapshot.isValid(.init(column: 13, row: 6)))
    }

    @Test func occupiedOrInvalidMoveKeepsOriginalPlacement() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        try store.buy(.stool)
        try store.placeFromBag(.stool, at: .init(column: 12, row: 8))
        let object = try #require(store.current.objects.last)
        #expect(!store.canPlace(.stool, at: store.demo.objects[0].anchor, moving: object.id))
        #expect(throws: V6GardenCommandError.self) {
            try store.move(object.id, to: .init(column: -100, row: -100))
        }
        #expect(store.current.objects.last?.anchor == object.anchor)
        #expect(store.formal.objects.isEmpty)
    }

    @Test func birdStationPreviewAndReleaseUseTheSameTwoByTwoFootprint() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .demo)
        let station = try #require(store.current.objects.first { $0.kind == .birdStation })
        #expect(station.kind.footprint.columns == 2)
        #expect(station.kind.footprint.rows == 2)
        #expect(station.occupiedCells.count == 4)

        // The anchor is in bounds, but one cell of the 2×2 footprint is outside.
        let partialEdge = V6GardenCell(column: 2, row: 8)
        #expect(V6ExperienceSnapshot.isValid(partialEdge))
        #expect(!store.canPlace(.birdStation, at: partialEdge, moving: station.id))
        #expect(throws: V6GardenCommandError.self) { try store.move(station.id, to: partialEdge) }
        #expect(store.current.objects.first { $0.id == station.id }?.anchor == station.anchor)

        let target = V6GardenCell(column: 12, row: 8)
        #expect(store.canPlace(.birdStation, at: target, moving: station.id))
        let preview = V6GardenObject(kind: .birdStation, anchor: target).occupiedCells
        try store.move(station.id, to: target)
        #expect(store.current.objects.first { $0.id == station.id }?.occupiedCells == preview)
        #expect(store.formal.objects.isEmpty)
    }

    @Test func pavingPersistsAndCanRestoreGrass() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        let cell = V6GardenCell(column: 7, row: 7)
        try store.pave(.path, at: cell)
        #expect(store.current.pavedCells == [cell])
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.current.pavedCells == [cell])
        try store.pave(.grass, at: cell)
        #expect(store.current.pavedCells?.isEmpty == true)
        #expect(store.current.points == 0)
    }

    @Test func clearingFormalProgressRemovesPhotosAndWallButLeavesDemoAlone() throws {
        let (store, defaults, suite, url) = makeStore()
        let photos = url.deletingPathExtension()
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: url)
            try? FileManager.default.removeItem(at: photos)
        }
        store.finishGinkgoExample()
        store.saveBadgeWall([.init(badgeID: "album-33", x: 0.4, y: 0.4)])
        try FileManager.default.createDirectory(at: photos, withIntermediateDirectories: true)
        try Data([1, 2, 3]).write(to: photos.appendingPathComponent("photo.jpg"))
        store.switchMode(to: .demo)
        try store.buy(.bench)
        let demoPoints = store.demo.points
        store.switchMode(to: .formal)
        try store.clearFormalProgress()
        #expect(store.formal.archives.isEmpty)
        #expect(store.formal.points == 0)
        #expect(store.formalBadgeWall.isEmpty)
        #expect(!store.isSignedInThisRun)
        #expect(!FileManager.default.fileExists(atPath: photos.path))
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(store.demo.points == demoPoints)
        #expect(store.demo.inventory[.bench] == 1)
    }

    @Test func prototypeSessionPersistsSeparatelyAndSignOutRetainsProgress() {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.switchMode(to: .formal)
        #expect(!store.isSignedInThisRun)
        store.completeLocalSignIn(name: "学长")
        store.finishGinkgoExample()
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.isSignedInThisRun)
        #expect(reopened.signedInAccount == "学长")
        reopened.signOut()
        let signedOut = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(!signedOut.isSignedInThisRun)
        #expect(signedOut.current.didCompleteGinkgoExample)
    }

    @Test func pageTenFreeRevisitNeedsDescriptionAndKeepsLetterPending() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/initial-page10.jpg"))
        let archive = try #require(store.current.archives.first)
        let letter = try #require(store.letter(for: archive.id))
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/free-page10.jpg")
        let count = archive.photos.count
        let points = store.current.points
        #expect(throws: V6GardenCommandError.observationRequired) {
            try store.saveRevisit(photo, archiveID: archive.id, note: "  \n", change: "自由观察", intent: .free)
        }
        #expect(store.current.archives.first?.photos.count == count)
        #expect(store.current.points == points)
        let mark = V6ObservationPoint(x: 0.3, y: 0.7, label: "叶片 · 叶缘")
        try store.saveRevisit(photo, archiveID: archive.id, note: "没有明显变化", change: "自由观察", intent: .free, markedPoint: mark)
        #expect(!store.isLetterResolved(letter.id))
        #expect(store.current.archives.first?.photos.last?.markedPoint == mark)
        #expect(store.current.archives.first?.photos.last?.respondingToLetterID == nil)
        #expect(store.current.points == points + 70)
        try store.saveRevisit(photo, archiveID: archive.id, note: "没有明显变化", change: "自由观察", intent: .free)
        #expect(store.current.points == points + 70)
        #expect(store.current.archives.first?.photos.count == count + 1)
    }

    @Test func pageTenVirtualRevisitCompletesLetterAndAllowsOptionalRealSave() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/letter-first.jpg"))
        let archive = try #require(store.current.archives.first)
        let letter = try #require(store.letter(for: archive.id))
        let points = store.current.points
        let experience = store.current.experience ?? 0
        try store.readLetter(letter.id)
        #expect(store.current.points == points)
        #expect(!store.isLetterResolved(letter.id))
        #expect(!store.isVirtualRevisitCompleted(letter.id))
        try store.saveTwinObservation(archiveID: archive.id, finding: "分身的叶子变黄了")
        #expect(store.isLetterResolved(letter.id))
        #expect(store.isVirtualRevisitCompleted(letter.id))
        #expect(!store.isRealRevisitCompleted(letter.id))
        #expect(store.current.modelObservations?[letter.id] == "分身的叶子变黄了")
        #expect(store.current.points == points + 10)
        #expect(store.current.experience == experience + 10)
        #expect(store.pendingRewards.last?.knowledge == nil)
        #expect(store.pendingRewards.last?.companionExplanation == V6GinkgoObservation.companionExplanation)
        let rewardCount = store.pendingRewards.count
        try store.saveTwinObservation(archiveID: archive.id, finding: "重复保存")
        #expect(store.pendingRewards.count == rewardCount)
        #expect(store.current.modelObservations?[letter.id] == "分身的叶子变黄了")
        let virtualReopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(virtualReopened.isLetterResolved(letter.id))
        #expect(virtualReopened.isVirtualRevisitCompleted(letter.id))
        #expect(!virtualReopened.isRealRevisitCompleted(letter.id))
        #expect(virtualReopened.letters.contains { $0.id == letter.id })
        try store.saveRevisit(.init(origin: .library, imagePath: "/tmp/letter-library.jpg"), archiveID: archive.id,
                             note: "叶子还是绿色", change: "没有变黄", intent: .leafColor, letterID: letter.id)
        #expect(store.isLetterResolved(letter.id))
        #expect(!store.isRealRevisitCompleted(letter.id))
        #expect(store.current.archives.first?.photos.last?.learningNote == nil)
        let real = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/letter-real.jpg")
        try store.saveRevisit(real, archiveID: archive.id, note: "叶子还是绿色", change: "没有变黄", intent: .leafColor, letterID: letter.id)
        #expect(store.isLetterResolved(letter.id))
        #expect(store.isRealRevisitCompleted(letter.id))
        #expect(store.current.resolvedLetterRecords?[letter.id] == real.id)
        #expect(store.current.archives.first?.photos.last?.learningNote == V6GinkgoObservation.realRevisitKnowledge)
        #expect(store.current.points == points + 80)
        #expect(store.current.experience == experience + 35)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.isLetterResolved(letter.id))
        #expect(reopened.letters.contains { $0.id == letter.id })
        #expect(reopened.current.archives.first?.photos.last?.respondingToLetterID == letter.id)
        #expect(reopened.current.archives.first?.photos.last?.learningNote == V6GinkgoObservation.realRevisitKnowledge)
        try reopened.readLetter(letter.id)
        try reopened.saveTwinObservation(archiveID: archive.id)
        try reopened.saveRevisit(real, archiveID: archive.id, note: "叶子还是绿色", change: "没有变黄", intent: .leafColor, letterID: letter.id)
        #expect(reopened.current.points == points + 80)
    }

    @Test func pageTenDirectRealRevisitDoesNotAwardLaterVirtualObservation() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/direct-first.jpg"))
        let archive = try #require(store.current.archives.first)
        let letter = try #require(store.letter(for: archive.id))
        try store.readLetter(letter.id)
        try store.saveRevisit(.init(origin: .camera, imagePath: "/tmp/direct-revisit.jpg"), archiveID: archive.id,
                             note: "叶子还是绿色", change: "没有变黄", intent: .leafColor, letterID: letter.id)
        let points = store.current.points
        let experience = store.current.experience
        let rewards = store.pendingRewards.count
        try store.saveTwinObservation(archiveID: archive.id, finding: V6GinkgoObservation.finding)
        #expect(store.isLetterResolved(letter.id))
        #expect(store.isRealRevisitCompleted(letter.id))
        #expect(!store.isVirtualRevisitCompleted(letter.id))
        #expect(store.current.points == points)
        #expect(store.current.experience == experience)
        #expect(store.pendingRewards.count == rewards)
    }

    @Test func pageTenRejectsWrongLetterTargetAndUnrelatedArchive() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/target-first.jpg"))
        let archive = try #require(store.current.archives.first)
        let letter = try #require(store.letter(for: archive.id))
        let points = store.current.points
        let count = archive.photos.count
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/target-revisit.jpg")
        #expect(throws: V6GardenCommandError.wrongObject) {
            try store.saveRevisit(photo, archiveID: archive.id, note: "没有白果", change: "还没有白果", intent: .fruit, letterID: letter.id)
        }
        #expect(throws: V6GardenCommandError.wrongObject) {
            try store.saveRevisit(photo, archiveID: UUID(), note: "仍然绿色", change: "没有变黄", intent: .leafColor, letterID: letter.id)
        }
        #expect(throws: V6GardenCommandError.wrongObject) {
            try store.saveRevisit(photo, archiveID: archive.id, note: "仍然绿色", change: "自由观察", intent: .free, letterID: letter.id)
        }
        #expect(store.current.points == points)
        #expect(store.current.archives.first?.photos.count == count)
        #expect(!store.isLetterResolved(letter.id))
    }

    @Test func pageTenFruitLetterAcceptsNoFruitAsAValidFinding() throws {
        let (store, defaults, suite, url) = makeStore()
        defer { defaults.removePersistentDomain(forName: suite); try? FileManager.default.removeItem(at: url) }
        store.finishGinkgoExample()
        store.confirmRealGinkgo(.init(origin: .camera, imagePath: "/tmp/fruit-first.jpg"))
        let archive = try #require(store.current.archives.first)
        let letter = try #require(store.letter(for: archive.id))
        var snapshot = store.current
        snapshot.letterTargets = [letter.id: .fruit]
        // Exercise the old save format. New tasks intentionally pin their target.
        snapshot.taskInstances = nil
        snapshot.contentSchemaVersion = nil
        try JSONEncoder().encode(snapshot).write(to: url, options: .atomic)
        let reopened = V6ExperienceStore(defaults: defaults, saveURL: url)
        #expect(reopened.letter(for: archive.id)?.target == .fruit)
        let photo = V6ObservationPhoto(origin: .camera, imagePath: "/tmp/fruit-none.jpg")
        let points = reopened.current.points
        try reopened.saveRevisit(photo, archiveID: archive.id, note: "同一根枝条上暂未见白果", change: "还没有白果", intent: .fruit, letterID: letter.id)
        #expect(reopened.isLetterResolved(letter.id))
        #expect(reopened.current.points == points + 70)
        #expect(reopened.current.archives.first?.photos.last?.observationNote == "同一根枝条上暂未见白果")
    }

}
