import CoreGraphics
import Foundation

/// The approved v7 preview is a single shared placement and rendering contract.
/// Explicit cells retain the mailbox-side island and the gaps around rocks.
enum V6GardenLayout {
    private struct Definition: Decodable {
        let version: Int
        let referenceSize: [Double]
        let cellSize: [Double]
        let origin: [Double]
        let cells: [V6GardenCell]
    }
    private static let definition: Definition = {
        do {
            let data = try V6BundledContentSource().data(named: "v6-garden-grid")
            let value = try JSONDecoder().decode(Definition.self, from: data)
            precondition(value.version == 3 && value.referenceSize == [393, 852] && value.cellSize == [48, 24]
                         && value.origin.count == 2 && Set(value.cells).count == value.cells.count)
            return value
        } catch { preconditionFailure("Missing approved garden layout: \(error)") }
    }()
    static var version: Int { definition.version }
    static var origin: CGPoint { CGPoint(x: definition.origin[0], y: definition.origin[1]) }
    static let cells = Set(definition.cells)
    static let orderedCells = definition.cells.sorted { $0.row == $1.row ? $0.column < $1.column : $0.row < $1.row }
    private static let alphaByCell = Dictionary(uniqueKeysWithValues: orderedCells.map { cell in
        var alpha = 1.0
        for ring in 1...2 {
            if ((cell.row - ring)...(cell.row + ring)).contains(where: { row in
                ((cell.column - ring)...(cell.column + ring)).contains { column in
                    !cells.contains(.init(column: column, row: row))
                }
            }) { alpha = ring == 1 ? 0.4 : 0.75; break }
        }
        return (cell, alpha)
    })
    static func edgeOpacity(for cell: V6GardenCell) -> Double { alphaByCell[cell] ?? 0 }

    /// Keep valid placements. Relocate obstructed legacy items to the nearest
    /// free footprint, preserving identity, growth, care and harvest metadata.
    /// A full garden returns the item to its bag instead of deleting it.
    @discardableResult
    static func migrate(_ state: inout V6ExperienceSnapshot) -> Bool {
        guard (state.layoutVersion ?? 2) < version else { return false }
        let blocked = state.blockedWaterCells ?? []
        var occupied: Set<V6GardenCell> = []
        var pending: [Int] = []
        for index in state.objects.indices {
            let footprint = state.objects[index].occupiedCells
            if footprint.isSubset(of: cells), footprint.isDisjoint(with: occupied), footprint.isDisjoint(with: blocked) {
                occupied.formUnion(footprint)
            } else { pending.append(index) }
        }
        pending.sort {
            let a = state.objects[$0], b = state.objects[$1]
            if a.occupiedCells.count != b.occupiedCells.count { return a.occupiedCells.count > b.occupiedCells.count }
            return a.id.uuidString.lowercased() < b.id.uuidString.lowercased()
        }
        var returned: Set<UUID> = []
        for index in pending {
            var object = state.objects[index]
            let original = object.anchor
            let candidates = orderedCells.sorted {
                let a = distance($0, from: original), b = distance($1, from: original)
                return a == b ? ($0.row == $1.row ? $0.column < $1.column : $0.row < $1.row) : a < b
            }
            if let anchor = candidates.first(where: { cell in
                object.anchor = cell
                let footprint = object.occupiedCells
                return footprint.isSubset(of: cells) && footprint.isDisjoint(with: occupied) && footprint.isDisjoint(with: blocked)
            }) {
                object.anchor = anchor
                state.objects[index] = object
                occupied.formUnion(object.occupiedCells)
            } else {
                object = state.objects[index]
                returned.insert(object.id)
                state.inventory[object.kind, default: 0] += 1
                if object.kind.isPlant {
                    var stored = state.retrievedPlants ?? []
                    if !stored.contains(where: { $0.id == object.id }) { stored.append(object) }
                    state.retrievedPlants = stored
                }
            }
        }
        state.objects.removeAll { returned.contains($0.id) }
        state.dugCells.formIntersection(cells)
        state.pavedCells?.formIntersection(cells)
        for object in state.objects {
            if object.kind.isPlant {
                state.dugCells.formUnion(object.occupiedCells)
                state.pavedCells?.subtract(object.occupiedCells)
            } else { state.dugCells.subtract(object.occupiedCells) }
        }
        state.layoutVersion = version
        return true
    }

    private static func distance(_ a: V6GardenCell, from b: V6GardenCell) -> Int {
        let dx = a.column - b.column - a.row + b.row
        let dy = a.column - b.column + a.row - b.row
        return 4 * dx * dx + dy * dy
    }
}
