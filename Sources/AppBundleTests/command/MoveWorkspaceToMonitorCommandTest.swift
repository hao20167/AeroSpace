@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct MoveWorkspaceToMonitorCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        assertEquals(parseMoveWorkspaceToMonitorTarget("move-workspace-to-monitor next"), .relative(.next))
        assertEquals(parseMoveWorkspaceToMonitorTarget("move-workspace-to-monitor main"), .patterns([.main]))
    }

    @Test func testParseDoubleDash() {
        assertEquals(parseMoveWorkspaceToMonitorTarget("move-workspace-to-monitor -- next"), .patterns([.pattern("next")!]))
        assertEquals(parseCommand("move-workspace-to-monitor --").errorOrNil, "ERROR: Argument \'(left|down|up|right|next|prev|<monitor-pattern>)\' is mandatory")
    }

    @Test func testPrevMonitorReturnsToForceAssignedWorkspace() async {
        let secondary = setUpSecondaryMonitorForTests()
        config.workspaceToMonitorForceAssignment = ["a": [.main], "b": [.main]]
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        assertTrue(Workspace.get(byName: "x").focusWorkspace())
        Workspace.get(byName: "b").markAsMostRecentChild()

        await parseCommand("move-workspace-to-monitor secondary").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(secondary.visibleWorkspace.name, "x")
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "a")
    }
}

@MainActor
private func parseMoveWorkspaceToMonitorTarget(_ raw: String) -> MonitorTarget? {
    guard case .cmd(.cmd(let cmd)) = parseCommand(raw),
          let args = cmd.args as? MoveWorkspaceToMonitorCmdArgs
    else { return nil }
    return args.target.val
}
