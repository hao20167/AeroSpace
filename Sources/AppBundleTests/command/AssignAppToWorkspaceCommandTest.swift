@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct AssignAppToWorkspaceCommandTest {
    init() {
        setUpWorkspacesForTests()
        appToWorkspaceAssignments = [:]
    }

    @Test func testParse() {
        assertEquals(parseCommand("assign-app-to-workspace a").errorOrNil, "Mandatory option is not specified (--pid)")
        assertEquals(parseCommand("assign-app-to-workspace --pid 1").errorOrNil, "ERROR: Argument '<workspace>' is mandatory")
        testParseSingleCommandSucc(
            "assign-app-to-workspace --pid 1 a",
            AssignAppToWorkspaceCmdArgs(rawArgs: []).with(\.pid, 1).with(\.target, .initialized(.parse("a").getOrDie())),
        )
    }

    @Test func testMovesExistingAndFutureWindows() async {
        defer { appToWorkspaceAssignments = [:] }
        let user = Workspace.get(byName: "a")
        let agent = Workspace.get(byName: "b")
        assertTrue(user.focusWorkspace())
        let window = TestWindow.new(id: 1, parent: user.rootTilingContainer)

        let result = await parseCommand("assign-app-to-workspace --pid \(TestApp.shared.pid) b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 0)
        assertEquals(window.nodeWorkspace, agent)
        assertEquals(globalFocus.workspace, user)

        window.unbindFromParent()
        assertEquals(workspaceForNewWindow(of: TestApp.shared), agent)
    }

    @Test func testDeadProcess_fails() async {
        let result = await parseCommand("assign-app-to-workspace --pid \(Int32.max) b").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(result.exitCode.rawValue, 2)
        assertEquals(result.stderr, ["Process \(Int32.max) doesn't exist"])
        assertEquals(appToWorkspaceAssignments, [:])
    }
}
