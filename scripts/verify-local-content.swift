import Foundation

private struct CheckFailed: Error { let message: String }
private struct MemorySource: V6ContentSource {
    var files: [String: Data]
    func data(named name: String) throws -> Data {
        guard let data = files[name] else { throw CheckFailed(message: "missing file") }
        return data
    }
}
@main struct VerifyLocalContent {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let source = V6DirectoryContentSource(directory: root.appendingPathComponent("PlantQuest/Resources/Content"))
        let paths = FileManager.default.enumerator(at: root.appendingPathComponent("PlantQuest/Assets.xcassets"), includingPropertiesForKeys: nil)!
        var assets = Set<String>()
        for case let url as URL in paths where url.pathExtension == "imageset" { assets.insert(url.deletingPathExtension().lastPathComponent) }
        // Assets are split across catalogs in this project.
        let allPaths = FileManager.default.enumerator(at: root.appendingPathComponent("PlantQuest"), includingPropertiesForKeys: nil)!
        for case let url as URL in allPaths where url.pathExtension == "imageset" { assets.insert(url.deletingPathExtension().lastPathComponent) }
        let catalog = try V6ContentCatalog(source: source, assetExists: assets.contains)
        var count = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw CheckFailed(message: message) }; count += 1
        }
        func rejects(_ action: () throws -> Void, _ message: String) throws {
            do { try action() } catch { count += 1; return }
            throw CheckFailed(message: message)
        }
        try check(catalog.plants.count == 14 && catalog.tasks.count == 10, "catalog incomplete")
        try check(catalog.plant("ginkgo_biloba")?.id == "ginkgo", "recognition mapping")
        try check(catalog.plant("prunus_serrulata")?.id == "cherry" && catalog.plant("cherry")?.capabilities.recognition == true, "cherry exact taxon mapping")
        try check(["acer_palmatum", "acer_buergerianum"].allSatisfy { catalog.plant($0)?.id == "maple" } && catalog.plant("maple")?.capabilities.recognition == true, "maple exact taxa mapping")
        try check(["prunus_persica", "prunus_mume", "prunus_cerasifera"].allSatisfy { catalog.plant($0) == nil }, "nearby Prunus taxa cannot unlock cherry")
        try check(catalog.plant("ginkgo")?.garden?.footprint.columns == 3, "ginkgo footprint changed")
        try check(catalog.plant("sunflower")?.garden?.footprint.columns == 1, "sunflower footprint changed")
        try check(catalog.plant("ginkgo")?.garden?.groundCenter == [196,375], "seed ground center changed")
        try check(catalog.plant("ginkgo")?.garden?.demoMatureScale == 0.78, "demo tree scale changed")
        let ginkgo = catalog.plant("ginkgo")!
        try check(ginkgo.twinStages?.map(\.id) == ["sapling", "unfolding", "green", "fruit", "yellow", "bare"], "Page 13 ginkgo stages")
        try check(ginkgo.twinStages?.first(where: { $0.id == "fruit" })?.referenceOnly == true, "ginkgo reproductive state must remain reference")
        let twins = catalog.plants.filter { $0.capabilities.twin }
        try check(twins.count == 8 && twins.flatMap { $0.twinStages ?? [] }.count == 45, "eight plants and 45 stages")
        for plant in twins {
            try check(plant.hasTwinTimeline && plant.twinStages!.allSatisfy { $0.dimension != nil && $0.sourceNodeID != nil }, "stage identity and dimensions: \(plant.id)")
            let anchors = plant.twinStages!.compactMap(\.groundAnchor)
            try check(anchors.count == plant.twinStages!.count,"every stage has a calibrated root: \(plant.id)")
            for size in [(279.0,311.0),(345.0,305.0),(600.0,340.0)] {
                let placement = V6TwinStagePlacement(width:size.0,height:size.1,anchors:anchors)
                for anchor in anchors {
                    let origin = placement.origin(anchor:anchor)
                    try check(abs(origin.x + anchor[0] * placement.scale - placement.groundX) < 0.001
                              && abs(origin.y + anchor[1] * placement.scale - placement.groundY) < 0.001,
                              "stage root remains stationary in shared viewport: \(plant.id)")
                }
            }
        }
        try check(catalog.task("ginkgo-leaf-color")?.observation?.modelStageIDs == ["green", "yellow"], "leaf guide stage dependency")
        try check(catalog.task("ginkgo-fruit")?.observation?.organs == ["种子", "枝条"], "species-specific organ names")
        let valid = MemorySource(files: ["v6-plants": try source.data(named: "v6-plants"), "v6-tasks": try source.data(named: "v6-tasks")])
        let fallback = try V6ContentCatalog(source: MemorySource(files: [:]), fallback: valid)
        try check(fallback.plants.count == catalog.plants.count, "fallback failed")
        try rejects({ _ = try V6ContentCatalog(source: valid, assetExists: { _ in false }) }, "missing assets accepted")
        func altered(_ file: String, _ transform: (inout [String: Any]) -> Void) throws -> MemorySource {
            var files = valid.files
            var object = try JSONSerialization.jsonObject(with: files[file]!) as! [String: Any]
            transform(&object); files[file] = try JSONSerialization.data(withJSONObject: object)
            return MemorySource(files: files)
        }
        let future = try altered("v6-plants") { $0["schemaVersion"] = 9 }
        try rejects({ _ = try V6ContentCatalog(source: future) }, "future version accepted")
        let duplicate = try altered("v6-plants") { data in
            var plants = data["plants"] as! [[String:Any]]; plants.append(plants[0]); data["plants"] = plants
        }
        try rejects({ _ = try V6ContentCatalog(source: duplicate) }, "duplicate ID accepted")
        let invalidTask = try altered("v6-tasks") { data in
            var tasks = data["tasks"] as! [[String:Any]]; tasks[0]["speciesIDs"] = ["missing"]; data["tasks"] = tasks
        }
        try rejects({ _ = try V6ContentCatalog(source: invalidTask) }, "dangling species accepted")
        let unsupported = try altered("v6-tasks") { data in
            var tasks = data["tasks"] as! [[String:Any]]; tasks[0]["template"] = "runScript"; data["tasks"] = tasks
        }
        try rejects({ _ = try V6ContentCatalog(source: unsupported) }, "unknown template accepted")
        let missingGuideStage = try altered("v6-tasks") { data in
            var tasks = data["tasks"] as! [[String:Any]]
            var guide = tasks[0]["observation"] as! [String:Any]
            guide["modelStageIDs"] = ["missing-stage"]; tasks[0]["observation"] = guide; data["tasks"] = tasks
        }
        try rejects({ _ = try V6ContentCatalog(source: missingGuideStage) }, "guide with missing state accepted")
        for invalid in ["day", "stage", "duplicate", "outcome"] {
            let malformed = try altered("v6-tasks") { data in
                var tasks = data["tasks"] as! [[String: Any]]
                var schedule = tasks[0]["schedule"] as! [String: Any]
                var windows = schedule["windows"] as! [[String: Any]]
                if invalid == "day" { windows[0]["startMonthDay"] = 230 }
                if invalid == "stage" { windows[0]["suggestedStageID"] = "missing" }
                if invalid == "duplicate" { windows.append(windows[0]) }
                if invalid == "outcome" {
                    var guide = tasks[0]["observation"] as! [String: Any]
                    guide["outcomeKinds"] = ["wrong": "present"]; tasks[0]["observation"] = guide
                }
                schedule["windows"] = windows; tasks[0]["schedule"] = schedule; data["tasks"] = tasks
            }
            try rejects({ _ = try V6ContentCatalog(source: malformed) }, "invalid schedule accepted: \(invalid)")
        }
        try check(twins.allSatisfy { species in catalog.tasks.contains { $0.template == .observation && $0.speciesIDs.contains(species.id) } }, "eight plants have observation topics")
        let duplicateStage = try altered("v6-plants") { data in
            var plants = data["plants"] as! [[String:Any]]
            var stages = plants[0]["twinStages"] as! [[String:Any]]
            stages.append(stages[0]); plants[0]["twinStages"] = stages; data["plants"] = plants
        }
        try rejects({ _ = try V6ContentCatalog(source: duplicateStage) }, "duplicate twin stage accepted")
        let expandedPlants = try altered("v6-plants") { data in
            var plants = data["plants"] as! [[String:Any]]
            var plant = plants[0]; plant["id"] = "test-species"; plant["modelIDs"] = ["test_model"]; plants.append(plant); data["plants"] = plants
        }
        var expanded = expandedPlants.files
        let expandedTasks = try altered("v6-tasks") { data in
            var tasks = data["tasks"] as! [[String:Any]]
            var task = tasks[0]; task["id"] = "test-observation"; task["speciesIDs"] = ["test-species"]; tasks.append(task); data["tasks"] = tasks
        }
        expanded["v6-tasks"] = expandedTasks.files["v6-tasks"]
        let added = try V6ContentCatalog(source: MemorySource(files: expanded))
        try check(added.plant("test_model")?.id == "test-species" && added.observationTask(speciesID: "test-species")?.id == "test-observation", "data-only extension failed")
        let observation = catalog.task("ginkgo-leaf-color")!
        var task = V6TaskInstance(definition: observation)
        try check(V6TaskEngine.apply(.saveVirtualFinding("发现"), to: &task) == nil, "unread claim")
        try check(V6TaskEngine.apply(.read, to: &task) == nil && V6TaskEngine.apply(.inspect, to: &task) == nil, "read/inspect rewarded")
        try check(V6TaskEngine.apply(.saveVirtualFinding(" \n"), to: &task) == nil, "blank claim")
        let virtual = V6TaskEngine.apply(.saveVirtualFinding("  叶子变黄了  "), to: &task)!
        try check(virtual.reward == .init(points:10, experience:10) && task.virtualFinding == "叶子变黄了", "virtual reward wrong")
        try check(V6TaskEngine.apply(.saveVirtualFinding("重复"), to: &task) == nil, "repeat virtual claim")
        let real = V6TaskEngine.apply(.saveRealRecord(UUID()), to: &task)!
        try check(real.reward == .init(points:40, experience:20), "real reward wrong")
        try check(V6TaskEngine.apply(.saveRealRecord(UUID()), to: &task) == nil, "repeat real claim")
        var skipped = V6TaskInstance(definition: observation)
        skipped.readAt = .now; skipped.skippedAt = .now
        try check(V6TaskEngine.apply(.saveVirtualFinding("发现"), to: &skipped) == nil && V6TaskEngine.apply(.saveRealRecord(UUID()), to: &skipped) == nil, "skipped task accepted")
        var expired = V6TaskInstance(definition: observation)
        expired.readAt = .now; expired.expiresAt = .distantPast
        try check(V6TaskEngine.apply(.saveVirtualFinding("发现"), to: &expired) == nil && V6TaskEngine.apply(.saveRealRecord(UUID()), to: &expired) == nil, "expired task accepted")
        var direct = V6TaskInstance(definition: observation)
        _ = V6TaskEngine.apply(.saveRealRecord(UUID()), to: &direct)
        _ = V6TaskEngine.apply(.read, to: &direct)
        try check(V6TaskEngine.apply(.saveVirtualFinding("变黄"), to: &direct) == nil, "real-first observation claim")
        let restored = try JSONDecoder().decode(V6TaskInstance.self, from: JSONEncoder().encode(task))
        try check(restored == task && restored.definition.version == observation.version, "pinned state roundtrip")
        let environment = catalog.task("sunflower-wet-soil")!
        var env = V6TaskInstance(definition: environment)
        try check(V6TaskEngine.apply(.adjustEnvironment(isSuitable:false), to: &env) == nil, "invalid adjustment rewarded")
        let adjustment = V6TaskEngine.apply(.adjustEnvironment(isSuitable:true), to: &env)!
        try check(adjustment.reward == .init(points:20,experience:20), "adjustment reward wrong")
        try check(V6TaskEngine.apply(.adjustEnvironment(isSuitable:true), to: &env) == nil, "repeat adjustment claim")
        let start = Date(timeIntervalSince1970: 1000)
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:true, duration:15), to: &env, now:start)
        try check(env.recoveryStartedAt == nil, "recovery before collection")
        _ = V6TaskEngine.apply(.collectReward, to: &env, now:start)
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:true, duration:15), to: &env, now:start)
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:true, duration:15), to: &env, now:start.addingTimeInterval(14))
        try check(env.recoveredAt == nil, "early recovery")
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:false, duration:15), to: &env, now:start.addingTimeInterval(14))
        try check(env.recoveryStartedAt == nil, "wet recovery not paused")
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:true, duration:15), to: &env, now:start.addingTimeInterval(20))
        _ = V6TaskEngine.apply(.advanceRecovery(isSuitable:true, duration:15), to: &env, now:start.addingTimeInterval(35))
        try check(env.recoveredAt == start.addingTimeInterval(35), "recovery not completed")
        try check(!V6GardenEnvironmentFacts(wetSoil:true).isSuitable(for:environment), "wet facts mismatch")
        print("PASS: \(count) content/task checks; \(catalog.plants.count) plants, \(catalog.tasks.count) tasks, all asset references exist")
    }
}
