import Foundation

enum PaneEdge: String, CaseIterable {
    case left, right, top, bottom

    // Coordinates start at the top left, in fractions of the destination pane.
    static func nearest(x: CGFloat, y: CGFloat) -> PaneEdge {
        if min(x, 1-x) <= min(y, 1-y) { return x < 0.5 ? .left : .right }
        return y < 0.5 ? .top : .bottom
    }
    var columns: Bool { self == .left || self == .right }
    var first: Bool { self == .left || self == .top }
}

// Slot zero always holds the main viewer. Other slots stay attached to their
// tab IDs when a preset moves their views or a tab changes position.
enum PaneLayout: Equatable {
    case slot(Int)
    case group(columns: Bool, children: [PaneLayout])

    static let limit = 4
    var slots: [Int] {
        switch self {
        case .slot(let id): return [id]
        case .group(_,let children): return children.flatMap(\.slots)
        }
    }
    var fractions: [CGFloat] {
        guard case .group(_,let children) = self else { return [1] }
        // A pair of stacked tiles needs twice the width of one full strip.
        if children.count == 3 && slots.count == 4 {
            return children.map { CGFloat($0.slots.count)/4 }
        }
        return Array(repeating:1/CGFloat(children.count),count:children.count)
    }
    func inserting(_ id:Int, at target:Int, edge:PaneEdge) -> PaneLayout {
        let all = slots
        guard all.count < Self.limit, !all.contains(id), all.contains(target) else { return self }
        switch self {
        case .slot:
            return .group(columns:edge.columns, children:edge.first ? [.slot(id),self] : [self,.slot(id)])
        case .group(let columns,let children):
            return .group(columns:columns, children:children.map { $0.inserting(id,at:target,edge:edge) })
        }
    }
    func removing(_ id:Int) -> PaneLayout? {
        switch self {
        case .slot(let value): return value == id ? nil : self
        case .group(let columns,let children):
            let rest = children.compactMap { $0.removing(id) }
            return rest.count == 1 ? rest.first : .group(columns:columns,children:rest)
        }
    }
    func swapping(_ a:Int,_ b:Int) -> PaneLayout {
        switch self {
        case .slot(let n): return .slot(n == a ? b : n == b ? a : n)
        case .group(let columns,let children):
            return .group(columns:columns,children:children.map { $0.swapping(a,b) })
        }
    }
}

enum PanePreset: String, CaseIterable {
    case columns2 = "Two columns"
    case rows2 = "Two rows"
    case columns3 = "Three columns"
    case rows3 = "Three rows"
    case left = "Left half + two right quarters"
    case right = "Two left quarters + right half"
    case top = "Top half + two bottom quarters"
    case bottom = "Two top quarters + bottom half"
    case grid = "Four corners"
    case columns4 = "Four columns"
    case rows4 = "Four rows"
    case side = "Two columns + two right tiles"
    case stacked = "Two rows + two bottom tiles"
    case wide = "Two outer columns + two center tiles"
    case tall = "Two outer rows + two center tiles"

    var count:Int {
        switch self {
        case .columns2,.rows2: return 2
        case .columns3,.rows3,.left,.right,.top,.bottom: return 3
        default: return 4
        }
    }
    func layout(_ slots:[Int]) -> PaneLayout? {
        guard slots.count == count, Set(slots).count == count else { return nil }
        let p = slots.map(PaneLayout.slot)
        func cols(_ list:[PaneLayout]) -> PaneLayout { .group(columns:true,children:list) }
        func rows(_ list:[PaneLayout]) -> PaneLayout { .group(columns:false,children:list) }
        switch self {
        case .columns2,.columns3,.columns4: return cols(p)
        case .rows2,.rows3,.rows4: return rows(p)
        case .left: return cols([p[0],rows([p[1],p[2]])])
        case .right: return cols([rows([p[0],p[1]]),p[2]])
        case .top: return rows([p[0],cols([p[1],p[2]])])
        case .bottom: return rows([cols([p[0],p[1]]),p[2]])
        case .grid: return rows([cols([p[0],p[1]]),cols([p[2],p[3]])])
        case .side: return cols([p[0],p[1],rows([p[2],p[3]])])
        case .stacked: return rows([p[0],p[1],cols([p[2],p[3]])])
        case .wide: return cols([p[0],rows([p[1],p[2]]),p[3]])
        case .tall: return rows([p[0],cols([p[1],p[2]]),p[3]])
        }
    }
}
