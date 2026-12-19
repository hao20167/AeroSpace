@testable import AppBundle
import AppKit
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct MacosFullscreenTest {
    let workspace: Workspace
    let width: CGFloat

    init() {
        setUpWorkspacesForTests()
        config.enableNormalizationFlattenContainers = true
        config.enableNormalizationOppositeOrientationForNestedContainers = true
        config.automaticallyUnhideMacosHiddenApps = true
        workspace = Workspace.get(byName: "a")
        check(workspace.focusWorkspace())
        width = workspace.workspaceMonitorInfo.visibleRectPaddedByOuterGaps.width
    }

    /// The same order as in the real refresh session
    private func refresh() async throws {
        workspace.normalizeContainers()
        try await normalizeLayoutReason()
        workspace.normalizeContainers()
        try await workspace.layoutWorkspace()
    }

    private func setFullscreen(_ window: TestWindow, _ value: Bool) async throws {
        window.isMacosFullscreenForTest = value
        try await refresh()
        try await refresh()
    }

    @Test func testPreservePositionAndSize() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.5)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.2)
        let window3 = TestWindow.new(id: 3, parent: root, adaptiveWeight: width * 0.3)
        assertTrue(window3.focusWindow())

        try await setFullscreen(window1, true)
        assertEquals(workspace.macOsNativeFullscreenWindowsContainer.children, [window1])
        assertEquals(root.allLeafWindowsRecursive, [window2, window3])
        assertApproximatelyEquals([window2.hWeight, window3.hWeight], [width * 0.4, width * 0.6])

        try await setFullscreen(window1, false)
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1), .window(2), .window(3)]))
        assertApproximatelyEquals([window1.hWeight, window2.hWeight, window3.hWeight], [width * 0.5, width * 0.2, width * 0.3])
    }

    @Test func testPreservePositionAndSize_nestedContainer() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.7)
        let nested = TilingContainer.newVTiles(parent: root, adaptiveWeight: width * 0.3)
        let window2 = TestWindow.new(id: 2, parent: nested, adaptiveWeight: 100)
        let window3 = TestWindow.new(id: 3, parent: nested, adaptiveWeight: 300)
        try await refresh()
        let heights = [window2.vWeight, window3.vWeight]
        assertTrue(heights[0] < heights[1])

        for window in [window2, window3, window1] {
            try await setFullscreen(window, true)
            assertEquals(workspace.macOsNativeFullscreenWindowsContainer.children, [window])
            try await setFullscreen(window, false)
            assertEquals(
                workspace.rootTilingContainer.layoutDescription,
                .h_tiles([.window(1), .v_tiles([.window(2), .window(3)])]),
            )
            assertApproximatelyEquals([window1.hWeight, nested.hWeight], [width * 0.7, width * 0.3])
            assertApproximatelyEquals([window2.vWeight, window3.vWeight], heights)
        }
    }

    @Test func testPreservePositionAndSize_otherWindowsAreOnInvisibleSpace() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.7)
        let nested = TilingContainer.newVTiles(parent: root, adaptiveWeight: width * 0.3)
        let window2 = TestWindow.new(id: 2, parent: nested, adaptiveWeight: 100)
        let window3 = TestWindow.new(id: 3, parent: nested, adaptiveWeight: 300)
        try await refresh()
        let heights = [window2.vWeight, window3.vWeight]

        try await setFullscreen(window2, true)
        for window in [window1, window3] { window.lifeStatus = .invisible }
        try await refresh()
        try await setFullscreen(window2, false) // The window is back, but macOS is still switching the Space
        for window in [window3, window1] {
            window.lifeStatus = .alive
            try await refresh()
        }

        assertEquals(
            workspace.rootTilingContainer.layoutDescription,
            .h_tiles([.window(1), .v_tiles([.window(2), .window(3)])]),
        )
        assertApproximatelyEquals([window1.hWeight, nested.hWeight], [width * 0.7, width * 0.3])
        assertApproximatelyEquals([window2.vWeight, window3.vWeight], heights)
    }

    @Test func testPreservePosition_accordion() async throws {
        let root = workspace.rootTilingContainer
        root.layout = .accordion
        let windows = (1 ... 3).map { TestWindow.new(id: OpaqueWindowId($0), parent: root) }
        try await setFullscreen(windows[1], true)
        try await setFullscreen(windows[1], false)
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_accordion([.window(1), .window(2), .window(3)]))
    }

    @Test func testSeveralFullscreenWindows() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.6)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.4)
        try await setFullscreen(window1, true)
        try await setFullscreen(window2, true)
        assertTrue(root.isEffectivelyEmpty)
        try await setFullscreen(window1, false)
        try await setFullscreen(window2, false)
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1), .window(2)]))
        assertApproximatelyEquals([window1.hWeight, window2.hWeight], [width * 0.6, width * 0.4])
    }

    @Test func testChangeTheTreeWhileWindowIsFullscreen() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.8)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.1)
        let window3 = TestWindow.new(id: 3, parent: root, adaptiveWeight: width * 0.1)

        try await setFullscreen(window2, true)
        assertTrue(window3.focusWindow())
        await parseCommand("move left").cmdOrDie.run(.defaultEnv, .emptyStdin)
        window1.unbindFromParent()
        let window4 = TestWindow.new(id: 4, parent: workspace.rootTilingContainer, adaptiveWeight: WEIGHT_AUTO)
        try await refresh()
        assertEquals(workspace.rootTilingContainer.allLeafWindowsRecursive, [window3, window4])
        try await setFullscreen(window2, false)

        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(3), .window(2), .window(4)]))
        let weights = [window3.hWeight, window2.hWeight, window4.hWeight]
        assertApproximatelyEquals([weights.reduce(0, +)], [width])
        assertTrue(weights.allSatisfy { $0 > 0 })
    }

    @Test func testCloseAllSiblingsWhileWindowIsFullscreen() async throws {
        let root = workspace.rootTilingContainer
        TestWindow.new(id: 1, parent: root)
        let nested = TilingContainer.newVTiles(parent: root, adaptiveWeight: 1)
        let window2 = TestWindow.new(id: 2, parent: nested)
        let window3 = TestWindow.new(id: 3, parent: nested)
        try await setFullscreen(window2, true)
        window3.unbindFromParent()
        try await refresh()
        try await setFullscreen(window2, false)
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1), .window(2)]))
    }

    @Test func testDontLeaveGarbage_closeFullscreenWindow() async throws {
        let root = workspace.rootTilingContainer
        TestWindow.new(id: 1, parent: root)
        let window2 = TestWindow.new(id: 2, parent: root)
        try await setFullscreen(window2, true)
        window2.unbindFromParent()
        try await refresh()
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1)]))
    }

    @Test func testDontLeaveGarbage_moveFullscreenWindowToAnotherWorkspace() async throws {
        let root = workspace.rootTilingContainer
        TestWindow.new(id: 1, parent: root)
        let window2 = TestWindow.new(id: 2, parent: root)
        try await setFullscreen(window2, true)
        await parseCommand("move-node-to-workspace --window-id 2 b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        try await refresh()
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1)]))
        try await setFullscreen(window2, false)
        assertEquals(Workspace.get(byName: "b").rootTilingContainer.layoutDescription, .h_tiles([.window(2)]))
    }

    @Test func testFloatingWindowFloatsAgain() async throws {
        TestWindow.new(id: 1, parent: workspace.rootTilingContainer)
        let window2 = TestWindow.new(id: 2, parent: workspace.floatingWindowsContainer)
        try await setFullscreen(window2, true)
        try await setFullscreen(window2, false)
        assertEquals(workspace.floatingWindows, [window2])
        assertEquals(workspace.rootTilingContainer.layoutDescription, .h_tiles([.window(1)]))
    }

    @Test func testFrozenWorkspaceRemembersPosition() async throws {
        let root = workspace.rootTilingContainer
        let windows = (1 ... 3).map { TestWindow.new(id: OpaqueWindowId($0), parent: root) }
        try await setFullscreen(windows[1], true)
        let ids = FrozenWorkspace(workspace).rootTilingNode.children.map { child -> OpaqueWindowId? in
            switch child {
                case .window(let window): window.id
                case .container: nil
            }
        }
        assertEquals(ids, [1, 2, 3])
    }
}
