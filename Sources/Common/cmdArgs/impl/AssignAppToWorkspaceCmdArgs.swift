public struct AssignAppToWorkspaceCmdArgs: CmdArgs {
    /*conforms*/ public var commonState: CmdArgsCommonState
    public init(rawArgs: StrArrSlice) { self.commonState = .init(rawArgs) }
    public static let parser: CmdParser<Self> = .init(
        kind: .assignAppToWorkspace,
        help: assign_app_to_workspace_help_generated,
        flags: [
            "--pid": singleValueSubArgParser(\.pid, "<pid>") { Int32($0).toResult("Can't convert to Int32") },
        ],
        posArgs: [
            doubleDashArg(mandatory: false),
            newMandatoryPosArgParser(\.target, parseWorkspaceName, placeholder: "<workspace>"),
        ],
    )

    public var pid: Int32?
    public var target: Lateinit<WorkspaceName> = .uninitialized
}

func parseAssignAppToWorkspaceCmdArgs(_ args: StrArrSlice) -> ParsedCmd<AssignAppToWorkspaceCmdArgs> {
    parseSpecificCmdArgs(AssignAppToWorkspaceCmdArgs(rawArgs: args), args)
        .filter("Mandatory option is not specified (--pid)") { $0.pid != nil }
}

private func parseWorkspaceName(i: PosArgParserInput) -> ParsedCliArgs<WorkspaceName> {
    .init(WorkspaceName.parse(i.arg), advanceBy: 1)
}
