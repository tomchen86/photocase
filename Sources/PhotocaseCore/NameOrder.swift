import Foundation

extension Sequence {
    /// The elements in the order of the code points of their names, where two ways to write a letter with an accent are
    /// one. Swift's own order of strings will not do: a name that another one starts with can come before it or after
    /// it, by how each string is stored. A list in another order would be written again.
    func inOrder(of name: (Element) -> String) -> [Element] {
        let all = Array(self)
        // Most photos are the only file of their item.
        guard all.count > 1 else { return all }
        return all.map { (name: Array(name($0).precomposedStringWithCanonicalMapping.utf8), element: $0) }
            .sorted { $0.name.lexicographicallyPrecedes($1.name) }
            .map(\.element)
    }
}

extension Sequence<String> {
    var inOrder: [String] { inOrder { $0 } }
}
