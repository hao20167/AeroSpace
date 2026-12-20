@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct HiddenWorkspaceTest {
    let user: Workspace
    let hidden: Workspace

    init() {
        setUpWorkspacesForTests()
        config.hiddenWorkspaces = ["hidden"]
        updateFocusCache(nil)
        user = Workspace.get(byName: "a")
        hidden = Workspace.get(byName: "hidden")
        assertTrue(user.focusWorkspace())
    }

    @Test func testParseConfig() {
        let result = parseConfig("hidden-workspaces = ['a', 'b']")
        assertEquals(result.errors, [])
        assertEquals(result.config.hiddenWorkspaces, ["a", "b"])
        assertEquals(
            parseConfig("hidden-workspaces = ['a', 'a']").strErrors,
            ["[ERROR] hidden-workspaces: Contains duplicated workspace names"],
        )
    }

    @Test func testMoveNodeToWorkspace_floats() async {
        let window = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace hidden").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(hidden.floatingWindows, [window])
        assertTrue(hidden.rootTilingContainer.isEffectivelyEmpty)
    }

    @Test func testLeaveHiddenWorkspace_tilingWindowTilesAgain() async {
        let window = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace --focus-follows-window hidden").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(hidden.floatingWindows, [window])
        await parseCommand("move-node-to-workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(Workspace.get(byName: "a").rootTilingContainer.children, [window])
    }

    @Test func testLeaveHiddenWorkspace_floatingWindowFloats() async {
        let window = TestWindow.new(id: 1, parent: user.floatingWindowsContainer)
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace --focus-follows-window hidden").cmdOrDie.run(.defaultEnv, .emptyStdin)
        await parseCommand("move-node-to-workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(Workspace.get(byName: "a").floatingWindows, [window])
    }

    @Test func testLeaveHiddenWorkspace_newWindow() async throws {
        let window = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        _ = try await window.relayoutWindow(on: hidden, .nonCancellable, forceTile: true)
        assertEquals(hidden.floatingWindows, [window])
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(Workspace.get(byName: "a").rootTilingContainer.children, [window])

        // on-window-detected callbacks may request floating layout explicitly
        _ = try await window.relayoutWindow(on: hidden, .nonCancellable, forceTile: true)
        assertTrue(window.focusWindow())
        await parseCommand("layout floating").cmdOrDie.run(.defaultEnv, .emptyStdin)
        await parseCommand("move-node-to-workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(Workspace.get(byName: "a").floatingWindows, [window])
    }

    @Test func testLeaveHiddenWorkspace_normalizedWindowTilesAgain() async {
        let window = TestWindow.new(id: 1, parent: hidden.rootTilingContainer)
        hidden.normalizeContainers()
        assertEquals(hidden.floatingWindows, [window])
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace a").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(Workspace.get(byName: "a").rootTilingContainer.children, [window])
    }

    @Test func testLeaveHiddenWorkspace_mouse() async throws {
        let secondary = setUpSecondaryMonitorForTests()
        let target = Workspace.get(byName: "b")
        assertTrue(secondary.setVisibleWorkspace(target))
        assertTrue(hidden.focusWorkspace())
        let tiling = TestWindow.new(id: 1, parent: hidden.rootTilingContainer, rect: secondary.rect)
        hidden.normalizeContainers()
        let floating = TestWindow.new(id: 2, parent: hidden.floatingWindowsContainer, rect: secondary.rect)
        assertEquals(hidden.floatingWindows, [tiling, floating])

        try await moveWithMouse(tiling)
        try await moveWithMouse(floating)
        await refreshModel_nonCancellable()
        assertEquals(target.rootTilingContainer.children, [tiling])
        assertEquals(target.floatingWindows, [floating])
    }

    @Test func testLeaveHiddenWorkspace_minimized() async throws {
        config.automaticallyUnhideMacosHiddenApps = true // TestWindow doesn't have macApp
        let tiling = TestWindow.new(id: 1, parent: hidden.rootTilingContainer)
        hidden.normalizeContainers()
        let floating = TestWindow.new(id: 2, parent: hidden.floatingWindowsContainer)
        for window in [tiling, floating] {
            window.layoutReason = .macos(prevParentKind: .floatingWindowsContainer)
            window.bind(to: macosMinimizedWindowsContainer, adaptiveWeight: 1, index: INDEX_BIND_LAST)
        }

        try await normalizeLayoutReason() // Minimized windows are restored on the focused workspace
        await refreshModel_nonCancellable()
        assertEquals(user.rootTilingContainer.children, [tiling])
        assertEquals(user.floatingWindows, [floating])
    }

    @Test func testLeaveHiddenWorkspace_nativeFullscreen() async throws {
        config.automaticallyUnhideMacosHiddenApps = true // TestWindow doesn't have macApp
        let window = TestWindow.new(id: 1, parent: hidden.rootTilingContainer)
        hidden.normalizeContainers()
        assertTrue(window.focusWindow())
        window.isMacosFullscreenForTest = true
        try await normalizeLayoutReason()
        await parseCommand("move-node-to-workspace b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        window.isMacosFullscreenForTest = false
        try await normalizeLayoutReason()
        await refreshModel_nonCancellable()
        assertEquals(Workspace.get(byName: "b").rootTilingContainer.children, [window])
    }

    @Test func testLeaveHiddenWorkspace_afterLockScreen() async throws {
        resetClosedWindowsCache()
        defer { resetClosedWindowsCache() }
        TestWindow.new(id: 1, parent: hidden.rootTilingContainer)
        hidden.normalizeContainers()
        TestWindow.new(id: 2, parent: hidden.floatingWindowsContainer)

        cacheClosedWindowIfNeeded()
        hidden.floatingWindows.forEach { $0.unbindFromParent() }
        let tiling = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        let floating = TestWindow.new(id: 2, parent: user.rootTilingContainer)
        assertTrue(try await restoreClosedWindowsCacheIfNeeded(newlyDetectedWindow: floating))
        assertEquals(hidden.floatingWindows, [tiling, floating])

        for window in [tiling, floating] {
            assertTrue(window.focusWindow())
            await parseCommand("move-node-to-workspace b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        }
        assertEquals(Workspace.get(byName: "b").rootTilingContainer.children, [tiling])
        assertEquals(Workspace.get(byName: "b").floatingWindows, [floating])
    }

    @Test func testNormalization_floatsTilingWindows() {
        let window1 = TestWindow.new(id: 1, parent: hidden.rootTilingContainer)
        let nested = TilingContainer.newVTiles(parent: hidden.rootTilingContainer, adaptiveWeight: 1)
        let window2 = TestWindow.new(id: 2, parent: nested)
        hidden.normalizeContainers()
        assertEquals(hidden.floatingWindows, [window1, window2])
        assertTrue(hidden.rootTilingContainer.isEffectivelyEmpty)
    }

    @Test func testLayoutTiling_fails() async {
        let window = TestWindow.new(id: 1, parent: hidden.floatingWindowsContainer)
        assertTrue(window.focusWindow())
        let result = await parseCommand("layout tiling").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(result.stderr, ["Can't tile windows on workspace 'hidden'. It's listed in hidden-workspaces"])
        assertEquals(hidden.floatingWindows, [window])
    }

    @Test func testNativeFocus_invisible_givesFocusBack() {
        let userWindow = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        let hiddenWindow = TestWindow.new(id: 2, parent: hidden.floatingWindowsContainer)
        assertTrue(userWindow.focusWindow())
        hiddenWindow.nativeFocus()
        updateFocusCache(hiddenWindow)
        assertEquals(globalFocus.windowOrNil, userWindow)
        assertEquals(TestApp.shared.focusedWindow, userWindow)
        assertTrue(user.isVisible)
    }

    @Test func testNativeFocus_visible_followsFocus() {
        let window1 = TestWindow.new(id: 1, parent: hidden.floatingWindowsContainer)
        let window2 = TestWindow.new(id: 2, parent: hidden.floatingWindowsContainer)
        assertTrue(window1.focusWindow())
        updateFocusCache(window2)
        assertEquals(globalFocus.windowOrNil, window2)
    }

    @Test func testNewWindow() {
        assertEquals(workspaceForNewWindow(of: TestApp.shared), user)

        let hiddenWindow = TestWindow.new(id: 1, parent: hidden.floatingWindowsContainer)
        assertEquals(workspaceForNewWindow(of: TestApp.shared), hidden)

        // The app is also used outside the hidden workspace
        let userWindow = TestWindow.new(id: 2, parent: user.rootTilingContainer)
        assertEquals(workspaceForNewWindow(of: TestApp.shared), user)

        userWindow.unbindFromParent()
        hiddenWindow.unbindFromParent()
        assertTrue(hidden.focusWorkspace())
        assertEquals(workspaceForNewWindow(of: TestApp.shared), hidden)
    }

    @Test func testWorkspaceNext_skipsHidden() async {
        config.hiddenWorkspaces = ["b"]
        _ = Workspace.get(byName: "b")
        _ = Workspace.get(byName: "c")
        await parseCommand("workspace next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(globalFocus.workspace.name, "c")
    }

    @Test func testBackAndForth_skipsHidden() async {
        func focus(_ name: String) async {
            assertTrue(Workspace.get(byName: name).focusWorkspace())
            await checkOnFocusChangedCallbacks_nonCancellable()
        }
        func backAndForth() async -> String {
            await parseCommand("workspace-back-and-forth").cmdOrDie.run(.defaultEnv, .emptyStdin)
            return globalFocus.workspace.name
        }
        await focus("x")
        await focus("y")
        await focus("hidden")
        await focus("y")
        assertEquals(await backAndForth(), "x")

        await focus("y")
        await focus("hidden")
        assertEquals(await backAndForth(), "y")
    }

    @Test func testBackAndForth_hiddenWorkspaceGivesMonitorBack() async {
        let secondary = setUpSecondaryMonitorForTests()
        config.workspaceToMonitorForceAssignment = ["a": [.main], "b": [.secondary]]
        config.onFocusedMonitorChanged = .empty
        func run(_ command: String) async -> [String] {
            await parseCommand(command).cmdOrDie.run(.defaultEnv, .emptyStdin)
            await refreshModel_nonCancellable()
            return [mainMonitorInfo.visibleWorkspace.name, secondary.visibleWorkspace.name, globalFocus.workspace.name]
        }
        let toggle = "summon-workspace --fail-if-noop hidden || workspace-back-and-forth"
        assertEquals(await run("workspace b"), ["a", "b", "b"])
        assertEquals(await run("workspace a"), ["a", "b", "a"])
        assertEquals(await run(toggle), ["hidden", "b", "hidden"])
        assertEquals(await run("focus-monitor secondary"), ["hidden", "b", "b"])
        assertEquals(await run("focus-monitor main"), ["hidden", "b", "hidden"])
        assertEquals(await run(toggle), ["a", "b", "a"])

        assertEquals(await run(toggle), ["hidden", "b", "hidden"])
        assertEquals(await run("focus-monitor secondary"), ["hidden", "b", "b"])
        assertEquals(await run(toggle), ["a", "hidden", "hidden"])
        assertEquals(await run(toggle), ["a", "b", "b"])
    }

    @Test func testStubWorkspaceIsNeverHidden() {
        assertTrue(hidden.focusWorkspace())
        assertTrue(user.focusWorkspace())
        hidden.markAsMostRecentChild()
        #expect(!getStubWorkspace(for: mainMonitorInfo).isHidden)
    }

    @Test func testMenuBar_showsReplacedWorkspace() {
        func item(_ type: TrayItemType, _ name: String, isActive: Bool) -> TrayItem {
            TrayItem(type: type, name: name, isActive: isActive, hasFullscreenWindows: false)
        }
        updateTrayText()
        assertEquals(TrayMenuModel.shared.trayText, "a")
        assertEquals(TrayMenuModel.shared.trayItems, [item(.workspace, "a", isActive: true)])
        #expect(!TrayMenuModel.shared.workspaces.contains { $0.name == "hidden" })

        assertTrue(hidden.focusWorkspace())
        Workspace.garbageCollectUnusedWorkspaces() // "a" is empty
        updateTrayText()
        assertEquals(TrayMenuModel.shared.trayText, "a")
        assertEquals(TrayMenuModel.shared.trayItems, [item(.replacedWorkspace, "a", isActive: false)])
        #expect(!TrayMenuModel.shared.workspaces.contains { $0.name == "hidden" || $0.isFocused })
        assertEquals(workspaceBackAndForthTarget?.name, "a")

        let secondary = setUpSecondaryMonitorForTests()
        config.workspaceToMonitorForceAssignment = ["b": [.secondary]]
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        assertTrue(Workspace.get(byName: "b").focusWorkspace())
        assertTrue(secondary.setVisibleWorkspace(Workspace.get(byName: "hidden")))
        assertTrue(Workspace.get(byName: "hidden").focusWorkspace())
        updateTrayText()
        assertEquals(TrayMenuModel.shared.trayItems, [item(.workspace, "a", isActive: false), item(.replacedWorkspace, "b", isActive: false)])
        assertEquals(workspaceBackAndForthTarget?.name, "b")
    }
}
