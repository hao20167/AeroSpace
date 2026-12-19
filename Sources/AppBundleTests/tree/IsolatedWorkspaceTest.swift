@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct IsolatedWorkspaceTest {
    let user: Workspace
    let isolated: Workspace

    init() {
        setUpWorkspacesForTests()
        config.isolatedWorkspaces = ["isolated"]
        updateFocusCache(nil)
        user = Workspace.get(byName: "a")
        isolated = Workspace.get(byName: "isolated")
        assertTrue(user.focusWorkspace())
    }

    @Test func testParseConfig() {
        let result = parseConfig("isolated-workspaces = ['a', 'b']")
        assertEquals(result.errors, [])
        assertEquals(result.config.isolatedWorkspaces, ["a", "b"])
        assertEquals(
            parseConfig("isolated-workspaces = ['a', 'a']").strErrors,
            ["[ERROR] isolated-workspaces: Contains duplicated workspace names"],
        )
    }

    @Test func testMoveNodeToWorkspace_floats() async {
        let window = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        assertTrue(window.focusWindow())
        await parseCommand("move-node-to-workspace isolated").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(isolated.floatingWindows, [window])
        assertTrue(isolated.rootTilingContainer.isEffectivelyEmpty)
    }

    @Test func testNormalization_floatsTilingWindows() {
        let window1 = TestWindow.new(id: 1, parent: isolated.rootTilingContainer)
        let nested = TilingContainer.newVTiles(parent: isolated.rootTilingContainer, adaptiveWeight: 1)
        let window2 = TestWindow.new(id: 2, parent: nested)
        isolated.normalizeContainers()
        assertEquals(isolated.floatingWindows, [window1, window2])
        assertTrue(isolated.rootTilingContainer.isEffectivelyEmpty)
    }

    @Test func testLayoutTiling_fails() async {
        let window = TestWindow.new(id: 1, parent: isolated.floatingWindowsContainer)
        assertTrue(window.focusWindow())
        let result = await parseCommand("layout tiling").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(result.stderr, ["Can't tile windows on workspace 'isolated'. It's listed in isolated-workspaces"])
        assertEquals(isolated.floatingWindows, [window])
    }

    @Test func testNativeFocus_invisible_givesFocusBack() {
        let userWindow = TestWindow.new(id: 1, parent: user.rootTilingContainer)
        let isolatedWindow = TestWindow.new(id: 2, parent: isolated.floatingWindowsContainer)
        assertTrue(userWindow.focusWindow())
        isolatedWindow.nativeFocus()
        updateFocusCache(isolatedWindow)
        assertEquals(globalFocus.windowOrNil, userWindow)
        assertEquals(TestApp.shared.focusedWindow, userWindow)
        assertTrue(user.isVisible)
    }

    @Test func testNativeFocus_visible_followsFocus() {
        let window1 = TestWindow.new(id: 1, parent: isolated.floatingWindowsContainer)
        let window2 = TestWindow.new(id: 2, parent: isolated.floatingWindowsContainer)
        assertTrue(window1.focusWindow())
        updateFocusCache(window2)
        assertEquals(globalFocus.windowOrNil, window2)
    }

    @Test func testNewWindow() {
        assertEquals(workspaceForNewWindow(of: TestApp.shared), user)

        let isolatedWindow = TestWindow.new(id: 1, parent: isolated.floatingWindowsContainer)
        assertEquals(workspaceForNewWindow(of: TestApp.shared), isolated)

        // The app is also used outside the isolated workspace
        let userWindow = TestWindow.new(id: 2, parent: user.rootTilingContainer)
        assertEquals(workspaceForNewWindow(of: TestApp.shared), user)

        userWindow.unbindFromParent()
        isolatedWindow.unbindFromParent()
        assertTrue(isolated.focusWorkspace())
        assertEquals(workspaceForNewWindow(of: TestApp.shared), isolated)
    }

    @Test func testWorkspaceNext_skipsIsolated() async {
        config.isolatedWorkspaces = ["b"]
        _ = Workspace.get(byName: "b")
        _ = Workspace.get(byName: "c")
        await parseCommand("workspace next").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(globalFocus.workspace.name, "c")
    }

    @Test func testBackAndForth_skipsIsolated() async {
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
        await focus("isolated")
        await focus("y")
        assertEquals(await backAndForth(), "x")

        await focus("y")
        await focus("isolated")
        assertEquals(await backAndForth(), "y")
    }

    @Test func testStubWorkspaceIsNeverIsolated() {
        assertTrue(isolated.focusWorkspace())
        assertTrue(user.focusWorkspace())
        isolated.markAsMostRecentChild()
        #expect(!getStubWorkspace(for: mainMonitorInfo).isIsolated)
    }
}
