import AppKit
import SwiftUI

/// The Sequences pane of the settings: the sequences of keys and text ClipBook
/// can insert between items when several items are pasted at once. Clicking a
/// sequence makes it the one used by default; the others are offered in the
/// command palette.
struct SequencesSettingsView: View {
    @ObservedObject var model: AppModel
    @State private var settingsWindow: NSWindow?

    private var sequences: [PasteInterItemSequence] {
        model.preferences.multiPasteSequences
    }

    private var defaultSequenceID: String {
        PasteInterItemSequence.resolved(id: model.preferences.multiPasteKey, in: sequences).id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSectionGroup(
                description: L10n.string("Keys pressed and text typed between items when you paste several items at once. Click a sequence to use it by default. The others are in the command palette.")
            ) {
                if sequences.isEmpty {
                    Text(L10n.string("Nothing is inserted between pasted items."))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                } else {
                    ForEach(sequences) { sequence in
                        PasteSequenceSettingsRow(
                            sequence: sequence,
                            isDefault: sequence.id == defaultSequenceID,
                            onSelect: {
                                model.preferences.multiPasteKey = sequence.id
                            },
                            onEdit: {
                                showEditor(for: sequence)
                            },
                            onDelete: {
                                delete(sequence)
                            }
                        )
                    }
                }
            }

            HStack(spacing: 12) {
                Spacer()
                Button(L10n.string("New Sequence...")) {
                    showEditor(for: nil)
                }
            }
        }
        .background(SettingsWindowAccessor(window: $settingsWindow))
    }

    private func save(_ sequence: PasteInterItemSequence) {
        if let index = sequences.firstIndex(where: { $0.id == sequence.id }) {
            model.preferences.multiPasteSequences[index] = sequence
        } else {
            model.preferences.multiPasteSequences.append(sequence)
        }
    }

    private func delete(_ sequence: PasteInterItemSequence) {
        let wasDefault = sequence.id == defaultSequenceID
        model.preferences.multiPasteSequences.removeAll { $0.id == sequence.id }
        if wasDefault {
            model.preferences.multiPasteKey = sequences.first?.id ?? PasteInterItemSequence.defaultID
        }
    }

    private func showEditor(for sequence: PasteInterItemSequence?) {
        guard let window = settingsWindow ?? NSApp.keyWindow else {
            return
        }

        let sheet = SheetReference()
        let editor = PasteSequenceEditor(
            sequence: sequence,
            onHeightChange: { height in
                // Resizing the window while AppKit lays it out makes the hosting
                // view ask for another constraints pass in the middle of that
                // layout, which AppKit answers with an exception. Waiting for
                // the next turn of the run loop resizes it after the layout.
                DispatchQueue.main.async {
                    sheet.setContentHeight(height)
                }
            },
            onCancel: {
                if let sheetWindow = sheet.window {
                    window.endSheet(sheetWindow)
                }
            },
            onSave: { savedSequence in
                save(savedSequence)
                if let sheetWindow = sheet.window {
                    window.endSheet(sheetWindow)
                }
            }
        )
        let controller = NSHostingController(rootView: editor)
        // The editor sets the height of the sheet itself, see `onHeightChange`.
        controller.sizingOptions = []
        let initialSize = controller.sizeThatFits(
            in: NSSize(width: PasteSequenceEditor.width, height: .greatestFiniteMagnitude)
        )
        let sheetWindow = NSWindow(contentViewController: controller)
        sheetWindow.setContentSize(NSSize(width: PasteSequenceEditor.width, height: ceil(initialSize.height)))
        sheetWindow.styleMask = [.titled]
        sheetWindow.titleVisibility = .hidden
        sheetWindow.titlebarAppearsTransparent = true
        sheetWindow.backgroundColor = .windowBackgroundColor
        sheetWindow.isReleasedWhenClosed = false
        sheet.window = sheetWindow
        window.beginSheet(sheetWindow)
    }
}

/// Lets the editor end the sheet it is shown in without the sheet window
/// holding itself through the editor's callbacks.
private final class SheetReference {
    weak var window: NSWindow?

    func setContentHeight(_ height: CGFloat) {
        guard let window, height > 0 else {
            return
        }

        let currentHeight = window.contentRect(forFrameRect: window.frame).height
        guard abs(currentHeight - ceil(height)) >= 1 else {
            return
        }

        // Grows and shrinks at the bottom, so the sheet stays attached under
        // the title bar of the Settings window.
        let contentRect = NSRect(origin: .zero, size: NSSize(width: PasteSequenceEditor.width, height: ceil(height)))
        var frame = window.frame
        let newSize = window.frameRect(forContentRect: contentRect).size
        frame.origin.y += frame.height - newSize.height
        frame.size = newSize
        window.setFrame(frame, display: true)
    }
}

private struct PasteSequenceSettingsRow: View {
    let sequence: PasteInterItemSequence
    let isDefault: Bool
    let onSelect: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .opacity(isDefault ? 1 : 0)
                .frame(width: 14)
                .accessibilityHidden(!isDefault)

            Text(sequence.title)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 18)

            PasteStepChips(steps: sequence.steps)

            SettingsActionsMenuButton(title: L10n.string("Sequence actions"), onEdit: onEdit, onDelete: onDelete)
                .frame(width: 24, height: 24)
        }
        .padding(.vertical, 9)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .accessibilityAddTraits(isDefault ? [.isButton, .isSelected] : .isButton)
    }
}

/// The steps of a sequence as small capsules, for example ⇥ ⇥ ↩.
private struct PasteStepChips: View {
    private static let maximumVisibleSteps = 6

    let steps: [PasteInterItemStep]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(steps.prefix(Self.maximumVisibleSteps).enumerated()), id: \.offset) { _, step in
                PasteStepChip(text: step.symbol)
            }
            if steps.count > Self.maximumVisibleSteps {
                Text("+\(steps.count - Self.maximumVisibleSteps)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct PasteStepChip: View {
    private static let maximumLength = 16

    let text: String

    /// Long text is shortened, so a chip never pushes the others out of the row.
    private var displayText: String {
        guard text.count > Self.maximumLength else {
            return text
        }
        return String(text.prefix(Self.maximumLength - 2)) + "…”"
    }

    var body: some View {
        Text(displayText)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
            .overlay {
                Capsule()
                    .stroke(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 1)
            }
    }
}

/// Edits the name and the steps of a sequence in a sheet.
struct PasteSequenceEditor: View {
    private struct EditableStep: Identifiable {
        let id = UUID()
        var step: PasteInterItemStep
    }

    /// The recorder waiting for a key: the one that adds a step, or the one of
    /// a key step being changed.
    private enum RecordingTarget: Equatable {
        case newStep
        case step(UUID)
    }

    static let width: CGFloat = 420
    /// Past this many steps the list scrolls, so the sheet stays on screen.
    private static let maximumVisibleSteps = 7
    private static let stepRowHeight: CGFloat = 45

    private struct HeightKey: PreferenceKey {
        static let defaultValue: CGFloat = 0

        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = nextValue()
        }
    }

    /// Identifies the row of the key being recorded for a new step, for the
    /// list to scroll to it.
    private static let newKeyStepRowID = "newKeyStep"

    private let sequenceID: String
    /// Receives the height the editor needs whenever it changes, for the sheet
    /// to fit it.
    let onHeightChange: (CGFloat) -> Void
    let onCancel: () -> Void
    let onSave: (PasteInterItemSequence) -> Void

    @State private var name: String
    @State private var steps: [EditableStep]
    @State private var recordingTarget: RecordingTarget?
    @FocusState private var focusedTextStepID: UUID?

    init(
        sequence: PasteInterItemSequence?,
        onHeightChange: @escaping (CGFloat) -> Void = { _ in },
        onCancel: @escaping () -> Void,
        onSave: @escaping (PasteInterItemSequence) -> Void
    ) {
        sequenceID = sequence?.id ?? UUID().uuidString
        self.onHeightChange = onHeightChange
        self.onCancel = onCancel
        self.onSave = onSave
        _name = State(initialValue: sequence?.name ?? "")
        _steps = State(initialValue: (sequence?.steps ?? []).map { EditableStep(step: $0) })
    }

    private var editedSequence: PasteInterItemSequence {
        PasteInterItemSequence(
            id: sequenceID,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            steps: steps.map(\.step).filter { !$0.isEmptyText }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsSectionGroup {
                SettingsRow(title: L10n.string("Sequence name")) {
                    TextField(L10n.string("Sequence name"), text: $name, prompt: Text(editedSequence.stepsTitle))
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 200)
                }
            }

            if visibleRowCount > Self.maximumVisibleSteps {
                ScrollViewReader { proxy in
                    ScrollView {
                        stepsGroup
                    }
                    .frame(height: CGFloat(Self.maximumVisibleSteps) * Self.stepRowHeight + 30)
                    .onChange(of: visibleRowCount) { _ in
                        if recordingTarget == .newStep {
                            proxy.scrollTo(Self.newKeyStepRowID, anchor: .bottom)
                        } else if let lastID = steps.last?.id {
                            proxy.scrollTo(lastID, anchor: .bottom)
                        }
                    }
                }
            } else {
                stepsGroup
            }

            HStack(spacing: 8) {
                Button(L10n.string("Add Key")) {
                    recordingTarget = .newStep
                }
                Button(L10n.string("Add Text")) {
                    let step = EditableStep(step: .text(""))
                    steps.append(step)
                    recordingTarget = nil
                    DispatchQueue.main.async {
                        focusedTextStepID = step.id
                    }
                }

                Spacer(minLength: 20)

                // While a recorder waits for a key, Return and Esc are recorded
                // instead of saving or closing the sheet.
                Button(L10n.string("Cancel"), action: onCancel)
                    .keyboardShortcut(recordingTarget == nil ? .cancelAction : nil)
                Button(L10n.string("Save")) {
                    onSave(editedSequence)
                }
                .keyboardShortcut(recordingTarget == nil ? .defaultAction : nil)
            }
            .padding(.horizontal, 2)
        }
        .padding(20)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(key: HeightKey.self, value: proxy.size.height)
            }
        )
        .onPreferenceChange(HeightKey.self) { height in
            onHeightChange(height)
        }
    }

    /// The steps plus the row of a key being recorded for a new step.
    private var visibleRowCount: Int {
        steps.count + (recordingTarget == .newStep ? 1 : 0)
    }

    private var stepsGroup: some View {
        SettingsSectionGroup(L10n.string("Steps")) {
            if visibleRowCount == 0 {
                Text(L10n.string("Add keys to press or text to type between pasted items."))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            } else {
                ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                    stepRow(step, at: index)
                        .id(step.id)
                }
                if recordingTarget == .newStep {
                    newKeyStepRow
                        .id(Self.newKeyStepRowID)
                }
            }
        }
    }

    /// Waits for the key of a new step at the end of the list. It goes away
    /// when recording is cancelled, and becomes a step when a key is pressed.
    private var newKeyStepRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "keyboard")
                .foregroundStyle(.secondary)
                .frame(width: 20)
            Text(L10n.string("Press Key"))
            Spacer(minLength: 12)
            KeyStepRecorder(title: "", isRecording: isRecordingBinding(.newStep)) { shortcut in
                steps.append(EditableStep(step: .key(shortcut)))
            }
            HStack(spacing: 2) {
                stepButton(systemName: "chevron.up", help: L10n.string("Move Up")) {}
                    .disabled(true)
                stepButton(systemName: "chevron.down", help: L10n.string("Move Down")) {}
                    .disabled(true)
                stepButton(systemName: "minus.circle", help: L10n.string("Remove")) {
                    recordingTarget = nil
                }
            }
        }
        .padding(.vertical, 7)
    }

    private func stepRow(_ step: EditableStep, at index: Int) -> some View {
        HStack(spacing: 8) {
            switch step.step {
            case .key:
                Image(systemName: "keyboard")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                Text(L10n.string("Press Key"))
                Spacer(minLength: 12)
                KeyStepRecorder(title: step.step.symbol, isRecording: isRecordingBinding(.step(step.id))) { shortcut in
                    if let index = steps.firstIndex(where: { $0.id == step.id }) {
                        steps[index].step = .key(shortcut)
                    }
                }
            case .text:
                Image(systemName: "textformat")
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
                Text(L10n.string("Type Text"))
                Spacer(minLength: 12)
                TextField(L10n.string("Text"), text: textBinding(for: step.id))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 150)
                    .focused($focusedTextStepID, equals: step.id)
            }

            HStack(spacing: 2) {
                stepButton(systemName: "chevron.up", help: L10n.string("Move Up")) {
                    moveStep(at: index, by: -1)
                }
                .disabled(index == 0)
                stepButton(systemName: "chevron.down", help: L10n.string("Move Down")) {
                    moveStep(at: index, by: 1)
                }
                .disabled(index == steps.count - 1)
                stepButton(systemName: "minus.circle", help: L10n.string("Remove")) {
                    removeStep(step.id)
                }
            }
        }
        .padding(.vertical, 7)
    }

    private func stepButton(systemName: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel(help)
    }

    private func isRecordingBinding(_ target: RecordingTarget) -> Binding<Bool> {
        Binding(
            get: { recordingTarget == target },
            set: { isRecording in
                if isRecording {
                    recordingTarget = target
                } else if recordingTarget == target {
                    recordingTarget = nil
                }
            }
        )
    }

    private func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: {
                guard let step = steps.first(where: { $0.id == id }), case .text(let text) = step.step else {
                    return ""
                }
                return text
            },
            set: { text in
                if let index = steps.firstIndex(where: { $0.id == id }) {
                    steps[index].step = .text(text)
                }
            }
        )
    }

    private func moveStep(at index: Int, by offset: Int) {
        let destination = index + offset
        guard steps.indices.contains(index), steps.indices.contains(destination) else {
            return
        }
        steps.swapAt(index, destination)
    }

    private func removeStep(_ id: UUID) {
        if recordingTarget == .step(id) {
            recordingTarget = nil
        }
        steps.removeAll { $0.id == id }
    }
}

/// A capsule that records the next key pressed, with its modifiers, as a step.
/// Unlike a shortcut recorder it takes keys without modifiers too, such as Tab
/// or Return, which is what most steps are.
struct KeyStepRecorder: View {
    let title: String
    @Binding var isRecording: Bool
    let onRecord: (String) -> Void

    @State private var draft: String?

    var body: some View {
        HStack(spacing: 4) {
            Text(isRecording ? (draft ?? L10n.string("Press a key...")) : title)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(isRecording ? .secondary : .primary)
                .lineLimit(1)
                .fixedSize()

            if isRecording {
                Button {
                    isRecording = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.string("Cancel recording"))
            }
        }
        .padding(.horizontal, 10)
        .frame(minWidth: 80, minHeight: 24)
        .background(Color(nsColor: .controlBackgroundColor), in: Capsule())
        .overlay {
            Capsule()
                .stroke(isRecording ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 1)
        }
        .contentShape(Capsule())
        .onTapGesture {
            draft = nil
            isRecording = true
        }
        .onChange(of: isRecording) { _ in
            draft = nil
        }
        .background(
            KeyStepCaptureView(
                isRecording: $isRecording,
                onDraftChange: { draft = $0 },
                onRecord: { shortcut in
                    isRecording = false
                    onRecord(shortcut)
                }
            )
        )
        .help(L10n.string("Click and press a key"))
    }
}

private struct KeyStepCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onDraftChange: (String?) -> Void
    let onRecord: (String) -> Void

    func makeNSView(context: Context) -> KeyStepCaptureNSView {
        KeyStepCaptureNSView()
    }

    func updateNSView(_ nsView: KeyStepCaptureNSView, context: Context) {
        nsView.isRecording = isRecording
        nsView.onDraftChange = onDraftChange
        nsView.onRecord = onRecord
        nsView.onCancel = { isRecording = false }

        if isRecording {
            DispatchQueue.main.async {
                guard nsView.isRecording, nsView.window?.firstResponder !== nsView else {
                    return
                }
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }
}

private final class KeyStepCaptureNSView: NSView {
    var isRecording = false
    var onDraftChange: ((String?) -> Void)?
    var onRecord: ((String) -> Void)?
    var onCancel: (() -> Void)?

    override var acceptsFirstResponder: Bool {
        true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)

        guard let window else {
            return
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey),
            name: NSWindow.didResignKeyNotification,
            object: window
        )
    }

    override func resignFirstResponder() -> Bool {
        cancelRecording()
        return true
    }

    /// Key equivalents reach the view hierarchy before the window's buttons
    /// and the main menu, so ⌘C or Return is recorded instead of acted on.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording, window?.firstResponder === self else {
            return super.performKeyEquivalent(with: event)
        }

        return record(event)
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording, record(event) else {
            super.keyDown(with: event)
            return
        }
    }

    override func flagsChanged(with event: NSEvent) {
        guard isRecording else {
            super.flagsChanged(with: event)
            return
        }

        let symbols = Self.modifiers(of: event).map(\.symbol).joined()
        onDraftChange?(symbols.isEmpty ? nil : symbols)
    }

    private func record(_ event: NSEvent) -> Bool {
        let command = event.modifierFlags.contains(.command)
        guard !event.isARepeat, let key = KeyboardShortcutParser.keyToken(for: event.keyCode, command: command) else {
            return false
        }

        let shortcut = (Self.modifiers(of: event).map(\.token) + [key]).joined(separator: "+")
        isRecording = false
        onDraftChange?(nil)
        onRecord?(shortcut)
        return true
    }

    @objc private func windowDidResignKey() {
        cancelRecording()
    }

    private func cancelRecording() {
        guard isRecording else {
            return
        }

        isRecording = false
        onDraftChange?(nil)
        onCancel?()
    }

    private static func modifiers(of event: NSEvent) -> [(token: String, symbol: String)] {
        let flags = event.modifierFlags
        var modifiers: [(token: String, symbol: String)] = []
        if flags.contains(.control) {
            modifiers.append(("control", "⌃"))
        }
        if flags.contains(.option) {
            modifiers.append(("option", "⌥"))
        }
        if flags.contains(.shift) {
            modifiers.append(("shift", "⇧"))
        }
        if flags.contains(.command) {
            modifiers.append(("cmd", "⌘"))
        }
        return modifiers
    }
}
