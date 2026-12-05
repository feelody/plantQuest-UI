import Foundation

/// Local deltas are replayed over the last server acknowledgement. Unchanged
/// fields retain server timestamps and balances rather than resubmitting a
/// stale, optimistic snapshot as a new action.
@MainActor enum V6CloudSync {
    static func applying(_ write: V6CloudPendingWrite, to server: V6ExperienceSnapshot) throws -> V6ExperienceSnapshot {
        var confirmed = server
        V6GardenLayout.migrate(&confirmed)
        var desired = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: write.snapshot)
        V6GardenLayout.migrate(&desired)
        guard let baseline = write.baseSnapshot else { return desired }
        var before = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: baseline)
        V6GardenLayout.migrate(&before)
        let normalizedBaseline = try JSONEncoder().encode(before), normalizedDesired = try JSONEncoder().encode(desired)
        let current = try JSONEncoder().encode(confirmed)
        let merged = patch(before: try JSONSerialization.jsonObject(with: normalizedBaseline),
                after: try JSONSerialization.jsonObject(with: normalizedDesired),
                           current: try JSONSerialization.jsonObject(with: current))
        var value = try JSONDecoder().decode(V6ExperienceSnapshot.self,
            from: JSONSerialization.data(withJSONObject: merged ?? [:]))
        value.points = max(0, confirmed.points + desired.points - before.points)
        value.experience = max(0, confirmed.totalExperience + desired.totalExperience - before.totalExperience)
        value.level = V6ProgressionPolicy.level(for: value.totalExperience)
        value.inventory = confirmed.inventory
        for (raw, delta) in write.inventoryDelta {
            if let kind = V6GardenObjectKind(rawValue: raw) {
                value.inventory[kind] = max(0, confirmed.inventory[kind, default: 0] + delta)
            }
        }
        let oldMaterials = before.harvestMaterials ?? [:], newMaterials = desired.harvestMaterials ?? [:]
        var materials = confirmed.harvestMaterials ?? [:]
        for key in Set(oldMaterials.keys).union(newMaterials.keys) {
            let delta = newMaterials[key, default: 0] - oldMaterials[key, default: 0]
            if delta != 0 { materials[key] = max(0, materials[key, default: 0] + delta) }
        }
        if !materials.isEmpty || confirmed.harvestMaterials != nil { value.harvestMaterials = materials }
        return value
    }

    /// Only reversible layout edits and consecutive digging can share a
    /// request. Planting, rewards, care and trading keep their causal order.
    static func coalescingKey(before: Data, after: Data, inventoryDelta: [String: Int]) throws -> String? {
        guard inventoryDelta.isEmpty,
              var old = try JSONSerialization.jsonObject(with: before) as? [String: Any],
              var new = try JSONSerialization.jsonObject(with: after) as? [String: Any] else { return nil }
        let oldObjects = old["objects"] as? [[String: Any]] ?? []
        let newObjects = new["objects"] as? [[String: Any]] ?? []
        func stationary(_ objects: [[String: Any]]) -> [[String: Any]] {
            objects.map { object in
                var copy = object; copy.removeValue(forKey: "anchor"); copy.removeValue(forKey: "facesRight")
                return copy
            }.sorted { ($0["id"] as? String ?? "") < ($1["id"] as? String ?? "") }
        }
        guard equal(stationary(oldObjects), stationary(newObjects)) else { return nil }
        let oldState = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: before)
        let newState = try JSONDecoder().decode(V6ExperienceSnapshot.self, from: after)
        let digs = newState.dugCells.subtracting(oldState.dugCells).count
        let isDig = digs > 0 && oldState.dugCells.isSubset(of: newState.dugCells)
        guard newState.points - oldState.points == (isDig ? -2 * digs : 0) else { return nil }
        if !isDig && oldState.dugCells != newState.dugCells { return nil }
        for key in ["objects", "dugCells", "pavedCells", "gardenName", "displayName", "city", "avatarID", "crownID", "points", "isGardenPublic", "likedFriendGarden"] {
            old.removeValue(forKey: key); new.removeValue(forKey: key)
        }
        // Forecasts are derived from the records, day and weather. Keep their
        // latest projection without treating a refresh as another user action.
        for key in ["contentSchemaVersion", "observationSchedulingVersion", "continuousTwinStates", "twinStateEstimates"] {
            old.removeValue(forKey: key); new.removeValue(forKey: key)
        }
        for key in ["taskInstances"] {
            if old[key] == nil && ((new[key] as? [Any])?.isEmpty == true || (new[key] as? [String: Any])?.isEmpty == true) {
                new.removeValue(forKey: key)
            }
        }
        for key in ["earnedBadgeIDs", "experienceEvents", "acknowledgedFurnitureUnlocks", "presentedCareRewards", "readLetterIDs"] {
            if let values = old[key] as? [String] { old[key] = values.sorted() }
            if let values = new[key] as? [String] { new[key] = values.sorted() }
        }
        guard equal(old, new) else { return nil }
        return isDig ? "dig" : "layout"
    }

    private static func equal(_ first: Any?, _ second: Any?) -> Bool {
        NSDictionary(dictionary: ["value": first ?? NSNull()])
            .isEqual(to: ["value": second ?? NSNull()])
    }

    private static func patch(before: Any?, after: Any?, current: Any?) -> Any? {
        if equal(before, after) { return current }
        guard let after else { return nil }
        if let old = before as? [String: Any], let new = after as? [String: Any] {
            var result = current as? [String: Any] ?? [:]
            for key in Set(old.keys).union(new.keys) {
                result[key] = patch(before: old[key], after: new[key], current: result[key])
            }
            return result
        }
        if let old = before as? [String], let new = after as? [String], let server = current as? [String] {
            let removed = Set(old).subtracting(new), added = Set(new).subtracting(old)
            return server.filter { !removed.contains($0) } + new.filter { added.contains($0) && !server.contains($0) }
        }
        if let old = before as? [[String: Any]], let new = after as? [[String: Any]],
           old.allSatisfy({ $0["id"] is String }), new.allSatisfy({ $0["id"] is String }) {
            let oldByID = Dictionary(uniqueKeysWithValues: old.map { ($0["id"] as! String, $0) })
            let newByID = Dictionary(uniqueKeysWithValues: new.map { ($0["id"] as! String, $0) })
            let server = current as? [[String: Any]] ?? []
            var result: [[String: Any]] = []
            for object in server {
                let id = object["id"] as? String ?? ""
                if oldByID[id] != nil && newByID[id] == nil { continue }
                if let updated = patch(before: oldByID[id], after: newByID[id] ?? object, current: object) as? [String: Any] {
                    result.append(updated)
                }
            }
            let serverIDs = Set(server.compactMap { $0["id"] as? String })
            result += new.filter { !serverIDs.contains($0["id"] as! String) && oldByID[$0["id"] as! String] == nil }
            return result
        }
        return after
    }
}
