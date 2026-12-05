import SwiftUI

/// Fence posts snap to vertices, rather than taking up the adjacent grass cells.
struct V6GardenVertex: Codable, Hashable {
    var column: Int
    var row: Int

    func offset(column: Int = 0, row: Int = 0) -> Self {
        .init(column: self.column + column, row: self.row + row)
    }
}

enum V6FenceKind: String, Codable, CaseIterable, Identifiable {
    case straight, corner, gate
    var id: Self { self }
    var title: String {
        switch self { case .straight: "直段"; case .corner: "转角"; case .gate: "门段" }
    }
}

enum V6FenceAxis: String, Codable, CaseIterable {
    case column, row
}

struct V6FenceEdge: Hashable {
    let start: V6GardenVertex
    let axis: V6FenceAxis

    var neighboringCells: [V6GardenCell] {
        let base = V6GardenCell(column: start.column, row: start.row)
        return [base, axis == .column
                ? .init(column: start.column, row: start.row - 1)
                : .init(column: start.column - 1, row: start.row)]
    }
}

struct V6FencePiece: Codable, Identifiable, Equatable {
    var id = UUID()
    var kind: V6FenceKind
    var start: V6GardenVertex
    var axis: V6FenceAxis = .column

    var axes: [V6FenceAxis] { kind == .corner ? [.column, .row] : [axis] }
    var edges: Set<V6FenceEdge> {
        Set(axes.flatMap { axis in
            (0..<2).map { step in
                V6FenceEdge(start: start.offset(column: axis == .column ? step : 0,
                                               row: axis == .row ? step : 0), axis: axis)
            }
        })
    }
    var endpoints: [V6GardenVertex] {
        [start] + axes.map { start.offset(column: $0 == .column ? 2 : 0,
                                         row: $0 == .row ? 2 : 0) }
    }

    func validationError(in snapshot: V6ExperienceSnapshot, ignoring id: UUID? = nil) -> V6GardenCommandError? {
        for edge in edges {
            guard edge.neighboringCells.contains(where: { V6ExperienceSnapshot.isValid($0) }) else { return .outOfBounds }
            // A perimeter fence is valid; a segment through a multi-cell object is not.
            if snapshot.objects.contains(where: { object in
                edge.neighboringCells.allSatisfy { object.occupiedCells.contains($0) }
            }) { return .occupied }
        }
        let occupied = Set((snapshot.fences ?? []).filter { $0.id != id }.flatMap(\.edges))
        return occupied.isDisjoint(with: edges) ? nil : .occupied
    }
}

extension V6GardenProjection {
    static func point(forVertex vertex: V6GardenVertex, in size: CGSize) -> CGPoint {
        let center = point(for: V6GardenCell(column: vertex.column, row: vertex.row), in: size)
        return CGPoint(x: center.x, y: center.y - 12 * scale(in: size))
    }

    static func vertex(at point: CGPoint, in size: CGSize) -> V6GardenVertex {
        let cell = cell(at: CGPoint(x: point.x, y: point.y + 12 * scale(in: size)), in: size)
        return .init(column: cell.column, row: cell.row)
    }
}

/// Exact Page 2 preview scale (67.2 / 145.6) and Page 6 original image bounds.
/// Both pictures keep their full transparent canvas; horizontal mirroring is
/// the same transform used by the left-facing Figma component.
struct V6FenceArtwork: View {
    let piece: V6FencePiece
    let size: CGSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(piece.axes, id: \.self) { axis in
                segment(axis: axis)
            }
        }.frame(width: size.width, height: size.height)
    }

    private func segment(axis: V6FenceAxis) -> some View {
        let isGate = piece.kind == .gate
        let side: CGFloat = isGate ? 238.420471 : 196.409637
        let x: CGFloat = isGate ? -48.691788 : -29.320494
        let y: CGFloat = isGate ? -159.621948 : -115.057838
        let factor = 67.2 / 145.6 * V6GardenProjection.scale(in: size)
        let start = V6GardenProjection.point(forVertex: piece.start, in: size)
        let xOffset = (x + side / 2 - 20.8) * factor
        let yOffset = (y + side / 2 - 10.4) * factor
        return Image(isGate ? "V6FenceGate" : "V6FenceStraight")
            .resizable().scaledToFit()
            .frame(width: side * factor, height: side * factor)
            .scaleEffect(x: axis == .row ? -1 : 1, y: 1)
            .position(x: start.x + (axis == .row ? -xOffset : xOffset), y: start.y + yOffset)
            .accessibilityHidden(true)
    }
}

struct V6FencePreview: View {
    let piece: V6FencePiece
    let valid: Bool
    let size: CGSize

    var body: some View {
        ZStack {
            V6FenceArtwork(piece: piece, size: size).opacity(0.65)
            Canvas { context, _ in
                let color: Color = valid ? .teal : .red
                for axis in piece.axes {
                    var line = Path()
                    line.move(to: V6GardenProjection.point(forVertex: piece.start, in: size))
                    line.addLine(to: V6GardenProjection.point(forVertex: piece.start.offset(
                        column: axis == .column ? 2 : 0, row: axis == .row ? 2 : 0), in: size))
                    context.stroke(line, with: .color(color), style: .init(lineWidth: 3, dash: [4, 3]))
                }
                for vertex in piece.endpoints {
                    let point = V6GardenProjection.point(forVertex: vertex, in: size)
                    context.fill(Path(ellipseIn: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8)),
                                 with: .color(color))
                }
            }.frame(width: size.width, height: size.height)
        }.allowsHitTesting(false)
    }
}

struct V6FencePanel: View {
    @Binding var kind: V6FenceKind
    @Binding var axis: V6FenceAxis
    let count: Int
    let hasDraft: Bool
    let isEditing: Bool
    let feedback: String?
    let onPlace: () -> Void
    let onRemove: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isEditing ? "调整这一段" : count == 0 ? "先定一个起点" : "已放下 \(count) 段，接着拼")
                    .font(.headline)
                Spacer()
                Button(action: { onDone() }) {
                    Text("完成")
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }
            Text(feedback ?? "拖到格线边缘，接头会自动贴齐。")
                .font(.footnote).foregroundStyle(V6ProfileStyle.ink.opacity(0.72))
                .accessibilityAddTraits(.updatesFrequently)
            HStack(spacing: 8) {
                ForEach(V6FenceKind.allCases) { option in
                    Button { kind = option } label: {
                        VStack(spacing: 3) {
                            V6FenceThumbnail(kind: option).frame(height: 36)
                            Text(option.title).font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(kind == option ? V6ProfileStyle.mint : .white,
                                    in: RoundedRectangle(cornerRadius: 14))
                    }
                    .accessibilityAddTraits(kind == option ? .isSelected : [])
                }
            }
            HStack(spacing: 8) {
                if kind != .corner {
                    Button {
                        axis = axis == .column ? .row : .column
                    } label: {
                        Label("换方向", systemImage: "arrow.left.arrow.right")
                            .font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                    }
                }
                if isEditing {
                    Button(role: .destructive, action: onRemove) {
                        Text("拆下")
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                }
                Button(action: onPlace) {
                    Text(isEditing ? "保存这一段" : "放下这一段")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(V6ProfileStyle.coral, in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(Rectangle())
                }
                    .disabled(!hasDraft).opacity(hasDraft ? 1 : 0.45)
            }
        }
        .buttonStyle(V6FullAreaButtonStyle())
        .foregroundStyle(V6ProfileStyle.ink)
        .padding(16)
        .background(Color(red: 1, green: 249 / 255, blue: 237 / 255), in: RoundedRectangle(cornerRadius: 24))
    }
}

private struct V6FenceThumbnail: View {
    let kind: V6FenceKind
    var body: some View {
        if kind == .corner {
            // Page 6 574:1110 / 574:1113. These are the two original
            // instances, with the same 52-point separation and mirror.
            GeometryReader { geometry in
                let factor = min(geometry.size.width / 204.24, geometry.size.height / 248.4096)
                ZStack {
                    Image("V6FenceStraight").resizable().scaledToFit()
                        .frame(width: 196.4096 * factor, height: 196.4096 * factor)
                        .scaleEffect(x: -1, y: 1)
                        .position(x: geometry.size.width / 2 + 3.916 * factor,
                                  y: geometry.size.height / 2 - 26 * factor)
                    Image("V6FenceStraight").resizable().scaledToFit()
                        .frame(width: 196.4096 * factor, height: 196.4096 * factor)
                        .position(x: geometry.size.width / 2 - 3.916 * factor,
                                  y: geometry.size.height / 2 + 26 * factor)
                }
            }.accessibilityHidden(true)
        } else {
            Image(kind == .gate ? "V6FenceGate" : "V6FenceStraight")
                .resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}
