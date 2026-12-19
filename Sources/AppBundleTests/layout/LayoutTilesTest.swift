@testable import AppBundle
import AppKit
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct LayoutTilesTest {
    let workspace: Workspace
    let width: CGFloat

    init() {
        setUpWorkspacesForTests()
        workspace = Workspace.get(byName: "a")
        check(workspace.focusWorkspace())
        width = workspace.workspaceMonitorInfo.visibleRectPaddedByOuterGaps.width
    }

    @Test func testInvisibleWindowComesBack_keepProportions() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.2)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.5)
        let window3 = TestWindow.new(id: 3, parent: root, adaptiveWeight: width * 0.3)

        window2.lifeStatus = .invisible
        try await workspace.layoutWorkspace()
        assertApproximatelyEquals([window1.hWeight, window3.hWeight], [width * 0.4, width * 0.6])

        window2.lifeStatus = .alive
        try await workspace.layoutWorkspace()
        assertApproximatelyEquals([window1.hWeight, window2.hWeight, window3.hWeight], [width * 0.2, width * 0.5, width * 0.3])
    }

    /// macOS doesn't make all the windows visible at once when you switch Spaces
    @Test func testInvisibleWindowsComeBackOneByOne_keepProportions() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.2)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.8)

        window2.lifeStatus = .invisible
        try await workspace.layoutWorkspace()
        window1.lifeStatus = .invisible
        try await workspace.layoutWorkspace()
        window2.lifeStatus = .alive
        try await workspace.layoutWorkspace()
        assertApproximatelyEquals([window2.hWeight], [width])

        window1.lifeStatus = .alive
        try await workspace.layoutWorkspace()
        assertApproximatelyEquals([window1.hWeight, window2.hWeight], [width * 0.2, width * 0.8])
    }

    @Test func testNoTombstones_splitTheDifferenceEvenly() async throws {
        let root = workspace.rootTilingContainer
        let window1 = TestWindow.new(id: 1, parent: root, adaptiveWeight: width * 0.4)
        let window2 = TestWindow.new(id: 2, parent: root, adaptiveWeight: width * 0.8)
        try await workspace.layoutWorkspace()
        assertApproximatelyEquals([window1.hWeight, window2.hWeight], [width * 0.3, width * 0.7])
    }
}

func assertApproximatelyEquals(_ actual: [CGFloat], _ expected: [CGFloat], sourceLocation: SourceLocation = #_sourceLocation) {
    if actual.count != expected.count || zip(actual, expected).contains(where: { abs($0 - $1) > 0.001 }) {
        failExpectedActual(expected, actual, sourceLocation: sourceLocation)
    }
}
