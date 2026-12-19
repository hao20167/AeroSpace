import Common

// macOS native fullscreen windows aren't part of the tiling tree. When a tiling window enters fullscreen, a placeholder
// takes its place in the tree. When the window exits fullscreen, it takes the place (and the weight) of the placeholder.
//
// The placeholder is an empty TilingContainer with .deadOrInvisible lifeStatus. Layout and commands skip such containers
// anyway, so only normalizeContainers needs to know about placeholders

extension Window {
    @MainActor func bindAsMacosFullscreenWindow(to workspace: Workspace) {
        if case .tilingContainer = windowParentCases {
            TilingContainer.newMacosFullscreenPlaceholder(owner: self).takePlace(of: self)
        }
        bind(to: workspace.macOsNativeFullscreenWindowsContainer, adaptiveWeight: WEIGHT_DOESNT_MATTER, index: INDEX_BIND_LAST)
    }

    /// Returns false if there is no place to return to
    @MainActor func returnToMacosFullscreenPlaceholder(in workspace: Workspace) -> Bool {
        guard let placeholder = workspace.rootTilingContainer.findMacosFullscreenPlaceholderRecursive(owner: self) else { return false }
        takePlace(of: placeholder)
        return true
    }
}

extension TilingContainer {
    /// The window might be closed or moved to another workspace while it's in fullscreen. In that case, nobody needs the placeholder
    var isActualMacosFullscreenPlaceholder: Bool {
        guard let owner = macosFullscreenPlaceholderOwner else { return false }
        return owner.parent is MacosFullscreenWindowsContainer && owner.nodeWorkspace == nodeWorkspace
    }

    fileprivate func findMacosFullscreenPlaceholderRecursive(owner: Window) -> TilingContainer? {
        if macosFullscreenPlaceholderOwner == owner { return self }
        return children.lazy.compactMap { ($0 as? TilingContainer)?.findMacosFullscreenPlaceholderRecursive(owner: owner) }.first
    }
}

extension TreeNode {
    /// `other` becomes unbound
    @MainActor func takePlace(of other: TreeNode) {
        let binding = other.unbindFromParent()
        // It's forbidden to bind new nodes to not alive containers, but it's fine to replace nodes that are already there.
        // normalizeContainers will derive the correct lifeStatus
        (binding.parent as? TilingContainer)?.lifeStatus = .alive
        bind(to: binding.parent, adaptiveWeight: binding.adaptiveWeight, index: binding.index)
    }
}
