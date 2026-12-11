import Foundation

enum FinderPathCopy: Equatable {
    case directory
    case selection

    func paths(target: URL?, selectedItems: [URL]?) -> [String] {
        switch self {
        case .directory:
            guard let target, target.isFileURL else { return [] }
            return [target.path]
        case .selection:
            guard let selectedItems, selectedItems.allSatisfy(\.isFileURL) else { return [] }
            return selectedItems.map(\.path)
        }
    }
}
