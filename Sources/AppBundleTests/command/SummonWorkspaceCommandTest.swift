@testable import AppBundle
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct SummonWorkspaceCommandTest {
    init() { setUpWorkspacesForTests() }

    @Test func testParse() {
        assertEquals(parseCommand("summon-workspace").errorOrNil, "ERROR: Argument '<workspace>' is mandatory")
        testParseSingleCommandSucc("summon-workspace foo", SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())))
    }

    @Test func testParseDoubleDash() {
        testParseSingleCommandSucc(
            "summon-workspace -- foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())),
        )
        testParseSingleCommandSucc(
            "summon-workspace --fail-if-noop -- foo",
            SummonWorkspaceCmdArgs(rawArgs: []).with(\.target, .initialized(.parse("foo").getOrDie())).with(\.failIfNoop, true),
        )
        assertEquals(parseCommand("summon-workspace --").errorOrNil, "ERROR: Argument '<workspace>' is mandatory")
        assertEquals(parseCommand("summon-workspace -- --fail-if-noop").errorOrNil, "ERROR: Workspace names starting with dash are disallowed")
    }

    @Test func testSummonVisibleWorkspace_prevMonitorReturnsToForceAssignedWorkspace() async {
        let secondary = setUpSecondaryMonitorForTests()
        config.workspaceToMonitorForceAssignment = ["a": [.main], "b": [.main], "c": [.secondary]]
        assertTrue(Workspace.get(byName: "a").focusWorkspace())
        assertTrue(Workspace.get(byName: "x").focusWorkspace())
        assertTrue(Workspace.get(byName: "c").focusWorkspace())
        Workspace.get(byName: "b").markAsMostRecentChild()

        await parseCommand("summon-workspace x").cmdOrDie.run(.defaultEnv, .emptyStdin)
        assertEquals(secondary.visibleWorkspace.name, "x")
        assertEquals(mainMonitorInfo.visibleWorkspace.name, "a")
    }
}
