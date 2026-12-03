import AppKit

final class EditMenuDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(self, selector: #selector(menuItemAdded),
                                               name: NSMenu.didAddItemNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(updateEditMenu),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        updateEditMenu()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        updateEditMenu()
    }

    @objc private func menuItemAdded() {
        // SwiftUI can rebuild the main menu when the active scene changes.
        DispatchQueue.main.async { [weak self] in self?.updateEditMenu() }
    }

    @objc private func updateEditMenu() {
        let hiddenActions = ["delete:", "selectAll:"]
        let editMenu = NSApp.mainMenu?.items.compactMap(\.submenu).first { menu in
            menu.items.contains { matches($0, action: "cut:") }
                && menu.items.contains { matches($0, action: "paste:") }
        }

        for item in editMenu?.items ?? [] where hiddenActions.contains(where: { matches(item, action: $0) }) {
            item.allowsKeyEquivalentWhenHidden = true
            item.isHidden = true
        }
    }

    private func matches(_ item: NSMenuItem, action: String) -> Bool {
        item.identifier?.rawValue == action || item.action.map(NSStringFromSelector) == action
    }
}
