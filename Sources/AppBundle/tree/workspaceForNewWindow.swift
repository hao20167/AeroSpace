import Common
import Foundation

/// See: assign-app-to-workspace command
@MainActor var appToWorkspaceAssignments: [pid_t: String] = [:]

/// Normally, new windows go to the focused workspace.
/// But if the app lives only on an isolated workspace then its new windows must not appear in front of the user
@MainActor func workspaceForNewWindow(of app: any AbstractApp) -> Workspace {
    if let assigned = appToWorkspaceAssignments[app.pid] { return Workspace.get(byName: assigned) }
    let windows = Workspace.all.flatMap(\.allLeafWindowsRecursive) + macosMinimizedWindowsContainer.allLeafWindowsRecursive
    let workspaces = windows.filter { $0.app.pid == app.pid }.map(\.nodeWorkspace).toSet()
    if case let workspace?? = workspaces.singleOrNil(), workspace.isIsolated { return workspace }
    return globalFocus.workspace
}
