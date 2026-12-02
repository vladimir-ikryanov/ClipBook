import AppKit
import SwiftUI

/// An ⋯ button that offers to edit or delete the row it is in.
struct SettingsActionsMenuButton: NSViewRepresentable {
    /// The tooltip and accessibility description, such as "Tag actions".
    let title: String
    let onEdit: () -> Void
    let onDelete: () -> Void

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.isBordered = false
        button.imagePosition = .imageOnly
        button.setButtonType(.momentaryChange)
        button.target = context.coordinator
        button.action = #selector(Coordinator.showMenu(_:))
        button.translatesAutoresizingMaskIntoConstraints = false
        configure(button)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.onEdit = onEdit
        context.coordinator.onDelete = onDelete
        configure(button)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onEdit: onEdit, onDelete: onDelete)
    }

    private func configure(_ button: NSButton) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 16, weight: .regular)
        button.image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: title)?
            .withSymbolConfiguration(configuration)
        button.toolTip = title
    }

    final class Coordinator: NSObject {
        var onEdit: () -> Void
        var onDelete: () -> Void

        init(onEdit: @escaping () -> Void, onDelete: @escaping () -> Void) {
            self.onEdit = onEdit
            self.onDelete = onDelete
        }

        @objc func showMenu(_ sender: NSButton) {
            let menu = NSMenu()
            menu.addItem(NSMenuItem(title: L10n.string("Edit..."), action: #selector(edit), keyEquivalent: ""))
            menu.addItem(NSMenuItem(title: L10n.string("Delete"), action: #selector(delete), keyEquivalent: ""))
            menu.items.forEach { $0.target = self }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
        }

        @objc private func edit() {
            onEdit()
        }

        @objc private func delete() {
            onDelete()
        }
    }
}
