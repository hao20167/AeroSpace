@testable import AppBundle
import AppKit
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct LayoutTilesTest {
    init() { setUpWorkspacesForTests() }

    @Test func testPreserveProportions() async throws {
        let workspace = Workspace.get(byName: name)
        assertEquals(workspace.focusWorkspace(), true)
        workspace.rootTilingContainer.apply {
            TestWindow.new(id: 1, parent: $0, adaptiveWeight: 1)
            TestWindow.new(id: 2, parent: $0, adaptiveWeight: 3)
        }
        try await workspace.layoutWorkspace()
        assertEquals(workspace.rootTilingContainer.children.map { $0.hWeight.rounded() }, [480, 1440])
    }

    @Test func testPreserveProportions_invisibleWindowsComeBackOneByOne() async throws {
        let workspace = Workspace.get(byName: name)
        assertEquals(workspace.focusWorkspace(), true)
        var nested: TilingContainer!
        workspace.rootTilingContainer.apply {
            TestWindow.new(id: 1, parent: $0, adaptiveWeight: 480)
            nested = TilingContainer.newHTiles(parent: $0, adaptiveWeight: 1440).apply {
                TestWindow.new(id: 2, parent: $0, adaptiveWeight: 1080)
                TestWindow.new(id: 3, parent: $0, adaptiveWeight: 360)
            }
        }
        let windows = workspace.allLeafWindowsRecursive

        windows[0].lifeStatus = .invisible
        try await workspace.layoutWorkspace()
        windows[1].lifeStatus = .invisible
        try await workspace.layoutWorkspace()
        assertEquals(nested.hWeight.rounded(), 1920)
        assertEquals(windows[2].hWeight.rounded(), 1920)

        windows[0].lifeStatus = .alive
        try await workspace.layoutWorkspace()
        windows[1].lifeStatus = .alive
        try await workspace.layoutWorkspace()
        assertEquals(workspace.rootTilingContainer.children.map { $0.hWeight.rounded() }, [480, 1440])
        assertEquals(nested.children.map { $0.hWeight.rounded() }, [1080, 360])
    }

    @Test func testNegativeWeights() async throws {
        let workspace = Workspace.get(byName: name)
        assertEquals(workspace.focusWorkspace(), true)
        workspace.rootTilingContainer.apply {
            TestWindow.new(id: 1, parent: $0, adaptiveWeight: -20)
            TestWindow.new(id: 2, parent: $0, adaptiveWeight: 1920)
        }
        try await workspace.layoutWorkspace()
        assertEquals(workspace.rootTilingContainer.children.map { $0.hWeight.rounded() }, [-10, 1930])
    }
}
