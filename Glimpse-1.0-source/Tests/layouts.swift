import Foundation

@main struct LayoutTests {
    static func check(_ tree: PaneLayout, _ ids: [Int]) {
        precondition(tree.slots == ids)
        precondition(abs(tree.fractions.reduce(0,+)-1) < 0.00001)
        if case .group(_,let children) = tree {
            precondition(children.count >= 2)
            for child in children { check(child, child.slots) }
        }
    }
    static func main() {
        precondition(PanePreset.allCases.count == 15)
        for preset in PanePreset.allCases {
            let ids = Array(0..<preset.count)
            let tree = preset.layout(ids)!
            check(tree,ids)
            precondition(preset.layout([0]) == nil)
            precondition(preset.layout(ids.map { _ in 0 }) == nil)
            if [.side,.stacked,.wide,.tall].contains(preset) {
                precondition(tree.fractions.sorted() == [0.25,0.25,0.5])
            }
            for id in ids {
                check(tree.removing(id)!,ids.filter { $0 != id })
                check(tree.swapping(0,id),ids.map { $0 == 0 ? id : $0 == id ? 0 : $0 })
                for edge in PaneEdge.allCases {
                    precondition(tree.inserting(id,at:id,edge:edge) == tree)
                    var expected = ids
                    if ids.count < 4 { expected.insert(4,at:id + (edge.first ? 0 : 1)) }
                    check(tree.inserting(4,at:id,edge:edge),expected)
                }
            }
        }
        let grid = PaneLayout.slot(0).inserting(2,at:0,edge:.bottom)
            .inserting(1,at:0,edge:.right).inserting(3,at:2,edge:.right)
        precondition(grid == PanePreset.grid.layout([0,1,2,3]))
        precondition(PaneEdge.nearest(x:0.1,y:0.5) == .left)
        precondition(PaneEdge.nearest(x:0.9,y:0.5) == .right)
        precondition(PaneEdge.nearest(x:0.5,y:0.1) == .top)
        precondition(PaneEdge.nearest(x:0.5,y:0.9) == .bottom)
        print("Passed 15 layouts, edge targeting, swaps, insertion limits and removal")
    }
}
