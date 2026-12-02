import AppKit
import SwiftUI

/// Reports the window the view is in, for example to show a sheet on it.
struct SettingsWindowAccessor: NSViewRepresentable {
    @Binding var window: NSWindow?

    func makeNSView(context: Context) -> SettingsWindowReportingView {
        let view = SettingsWindowReportingView()
        view.onWindowChange = { window = $0 }
        return view
    }

    func updateNSView(_ nsView: SettingsWindowReportingView, context: Context) {
        nsView.onWindowChange = { window = $0 }
    }
}

final class SettingsWindowReportingView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}
