import Foundation

protocol KeptStoring {
    func isKept(_ id: String) -> Bool
    func keep(_ id: String)
    func unkeep(_ id: String)
    func allKept() -> Set<String>
}

final class KeptStore: KeptStoring {
    private let defaults: UserDefaults
    private let key = "keptScreenshotIdentifiers"

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }
    func isKept(_ id: String) -> Bool { allKept().contains(id) }
    func keep(_ id: String) { var ids = allKept(); ids.insert(id); defaults.set(Array(ids), forKey: key) }
    func unkeep(_ id: String) { var ids = allKept(); ids.remove(id); defaults.set(Array(ids), forKey: key) }
    func allKept() -> Set<String> { Set(defaults.stringArray(forKey: key) ?? []) }
}
