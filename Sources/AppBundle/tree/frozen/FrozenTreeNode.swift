import AppKit
import Common

enum FrozenTreeNode: Sendable {
    case container(FrozenContainer)
    case window(FrozenWindow)
}

struct FrozenContainer: Sendable {
    let children: [FrozenTreeNode]
    let childIndicesInMruOrder: [Int]
    let layout: Layout
    let orientation: Orientation
    let weight: CGFloat

    @MainActor init(_ container: TilingContainer) {
        children = container.children.map {
            switch $0.nodeCases {
                case .window(let w): .window(FrozenWindow(w))
                case .tilingContainer(let c):
                    if let owner = c.macosFullscreenPlaceholderOwner, c.isActiveMacosFullscreenPlaceholder {
                        .window(FrozenWindow(id: owner.windowId, weight: getWeightOrNil(c) ?? 1))
                    } else {
                        .container(FrozenContainer(c))
                    }
                case .workspace,
                     .monitor,
                     .workspacesContainer,
                     .floatingWindowsContainer,
                     .macosMinimizedWindowsContainer,
                     .macosHiddenAppsWindowsContainer,
                     .macosFullscreenWindowsContainer,
                     .macosPopupWindowsContainer:
                    illegalChildParentRelation(child: $0, parent: container)
            }
        }
        childIndicesInMruOrder = container._mruChildren.compactMap { container.children.firstIndex(of: $0) }
        layout = container.layout
        orientation = container.orientation
        weight = getWeightOrNil(container) ?? 1
    }
}

struct FrozenWindow: Sendable {
    let id: OpaqueWindowId
    let weight: CGFloat
    var floatsOnlyOnHiddenWorkspace: Bool = false
}

extension FrozenWindow {
    @MainActor init(_ window: Window) {
        self.init(
            id: window.windowId,
            weight: getWeightOrNil(window) ?? 1,
            floatsOnlyOnHiddenWorkspace: window.floatsOnlyOnHiddenWorkspace,
        )
    }
}

@MainActor private func getWeightOrNil(_ node: TreeNode) -> CGFloat? {
    ((node.parent as? TilingContainer)?.orientation).map { node.getWeight($0) }
}
