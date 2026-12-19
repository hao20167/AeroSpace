@testable import AppBundle
import AppKit
import Common
import Testing

@MainActor
@Suite(.serializedGlobally)
struct FindTabBarTest {
    @Test func testFindsTabGroupWithAtLeastTwoTabs() throws {
        let twoTabs = window(
            subrole: kAXStandardWindowSubrole,
            children: [
                element(role: kAXButtonRole, tabs: nil),
                element(role: kAXTabGroupRole, tabs: nil),
                element(role: kAXTabGroupRole, tabs: 2),
            ],
        )
        #expect(try tabCount(twoTabs) == .res(2))

        let threeTabs = window(
            subrole: kAXStandardWindowSubrole,
            children: [
                element(role: kAXTabGroupRole, tabs: 1),
                element(role: kAXTabGroupRole, tabs: 3),
            ],
        )
        #expect(try tabCount(threeTabs) == .res(3))
    }

    @Test func testIgnoresSingleTabGroup() throws {
        let oneTab = window(subrole: kAXStandardWindowSubrole, children: [element(role: kAXTabGroupRole, tabs: 1)])
        #expect(try tabCount(oneTab) == .res(nil))
    }

    @Test func testIgnoresNonStandardWindow() throws {
        let dialog = window(subrole: kAXDialogSubrole, children: [element(role: kAXTabGroupRole, tabs: 2)])
        #expect(try tabCount(dialog) == .res(nil))
    }

    @Test func testCloseButtonsOfBackgroundTabs() throws {
        func tab(_ id: String, isSelected: Bool) -> Json {
            let closeButton: Json = .dict([kAXRoleAttribute: .string(kAXButtonRole), kAXIdentifierAttribute: .string(id)])
            var dict: [String: Json] = [kAXChildrenAttribute: .array([.dict([kAXRoleAttribute: .string(kAXImageRole)]), closeButton])]
            if isSelected { dict[kAXValueAttribute] = .bool(true) }
            return .dict(dict)
        }
        func closeButtons(_ tabs: [Json]) throws -> [String?] {
            let tabBar: Json = .dict([kAXRoleAttribute: .string(kAXTabGroupRole), kAXTabsAttribute: .array(tabs)])
            return try closeButtonsOfBackgroundTabs(of: window(subrole: kAXStandardWindowSubrole, children: [tabBar]), RunLoopJob(.cancellable))
                .map { $0.getIndividual(Ax.identifierAttr).valueOrNil() }
        }
        assertEquals(try closeButtons([tab("1", isSelected: false), tab("2", isSelected: true), tab("3", isSelected: false)]), ["1", "3"])
        assertEquals(try closeButtons([tab("1", isSelected: true)]), [])
        // Tabs inside the window (for example, NSTabView in settings) don't have close buttons
        assertEquals(try closeButtons([.dict([:]), .dict([:])]), [])
    }

    private func window(subrole: String, children: [Json]) -> [String: Json] {
        [kAXSubroleAttribute: .string(subrole), kAXChildrenAttribute: .array(children)]
    }

    private func element(role: String, tabs: Int?) -> Json {
        var dict: [String: Json] = [kAXRoleAttribute: .string(role)]
        if let tabs { dict[kAXTabsAttribute] = .array((0 ..< tabs).map { _ in .dict([:]) }) }
        return .dict(dict)
    }

    private func tabCount(_ window: [String: Json]) throws -> ResOrTimeout<Int?> {
        try findTabBar(of: window, RunLoopJob(.cancellable)).map { $0?.1 }
    }
}
