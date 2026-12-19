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

    @Test func testStubWorkspaceIsNeverHidden() {
        assertTrue(hidden.focusWorkspace())
        assertTrue(user.focusWorkspace())
        hidden.markAsMostRecentChild()
        #expect(!getStubWorkspace(for: mainMonitorInfo).isHidden)
    }

    @Test func testMenuBar_skipsHidden() {
        updateTrayText()
        assertEquals(TrayMenuModel.shared.trayText, "a")
        #expect(!TrayMenuModel.shared.workspaces.contains { $0.name == "hidden" })

        assertTrue(hidden.focusWorkspace())
        updateTrayText()
        assertEquals(TrayMenuModel.shared.trayText, "-")
        assertEquals(TrayMenuModel.shared.trayItems, [])
        #expect(!TrayMenuModel.shared.workspaces.contains { $0.name == "hidden" || $0.isFocused })
    }
}
