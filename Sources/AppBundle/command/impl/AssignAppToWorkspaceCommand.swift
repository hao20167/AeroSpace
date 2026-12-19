import Common
import Foundation

struct AssignAppToWorkspaceCommand: Command {
    let args: AssignAppToWorkspaceCmdArgs
    /*conforms*/ let shouldResetClosedWindowsCache = true

    func run(_ env: CmdEnv, _ io: CmdIo) -> BinaryExitCode {
        guard let pid = args.pid else { return .fail(io.err(bugPrompt())) }
        guard isProcessAlive(pid) else { return .fail(io.err("Process \(pid) doesn't exist")) }
        let workspace = Workspace.get(byName: args.target.val.raw)

        // The process might have never registered as an app, so MacApp.destroy isn't enough to clean up
        appToWorkspaceAssignments = appToWorkspaceAssignments.filter { isProcessAlive($0.key) }
        appToWorkspaceAssignments[pid] = workspace.name

        var result = BinaryExitCode.succ
        for window in Workspace.all.flatMap(\.allLeafWindowsRecursive) where window.app.pid == pid && window.nodeWorkspace != workspace {
            result = moveWindowToWorkspace(window, workspace, io, focusFollowsWindow: false, failIfNoop: false).and(result)
        }
        return result
    }
}

private func isProcessAlive(_ pid: pid_t) -> Bool { kill(pid, 0) == 0 || errno == EPERM }
