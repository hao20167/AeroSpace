import Common

@MainActor private var lastKnownNativeFocusedWindowId: OpaqueWindowId? = nil

/// The data should flow (from nativeFocused to focused) and
///                      (from nativeFocused to lastKnownNativeFocusedWindowId)
/// Alternative names: takeFocusFromMacOs, syncFocusFromMacOs
@MainActor func updateFocusCache(_ nativeFocused: Window?) {
    if nativeFocused?.parent is MacosPopupWindowsContainer {
        return
    }
    if nativeFocused?.windowId != lastKnownNativeFocusedWindowId {
        lastKnownNativeFocusedWindowId = nativeFocused?.windowId
        if let workspace = nativeFocused?.nodeWorkspace, workspace.isIsolated && !workspace.isVisible {
            globalFocus.windowOrNil?.nativeFocus() // Don't follow the focus. Give it back
        } else {
            _ = nativeFocused?.focusWindow()
        }
    }
    (nativeFocused?.app as? MacApp)?.lastFocusedNativeWindowOpaqueId = nativeFocused?.windowId
}
