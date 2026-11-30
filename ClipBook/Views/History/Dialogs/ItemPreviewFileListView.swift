import AppKit

/// The files of an item that holds several, one row for each file.
///
/// A table, because an item can hold thousands of files: it makes views only
/// for the rows in view. A stack view with a row for every file put them all
/// into one Auto Layout engine, whose memory grows with the square of the
/// number of rows; a few thousand files took tens of gigabytes and froze the
/// app as soon as the preview was built.
final class ItemPreviewFileListView: NSTableView, NSTableViewDataSource, NSTableViewDelegate {
  static let rowContentHeight: CGFloat = 32
  static let rowSpacing: CGFloat = 6
  static let edgeInset: CGFloat = 12

  private static let columnIdentifier = NSUserInterfaceItemIdentifier("file")
  private static let rowIdentifier = NSUserInterfaceItemIdentifier("fileRow")

  let filePaths: [String]

  init(filePaths: [String], frame: NSRect) {
    self.filePaths = filePaths
    super.init(frame: frame)

    let column = NSTableColumn(identifier: Self.columnIdentifier)
    column.resizingMask = .autoresizingMask
    column.width = frame.width
    addTableColumn(column)

    headerView = nil
    style = .plain
    backgroundColor = .clear
    gridStyleMask = []
    intercellSpacing = .zero
    selectionHighlightStyle = .none
    columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
    allowsColumnReordering = false
    allowsColumnResizing = false
    allowsColumnSelection = false
    allowsEmptySelection = true
    allowsTypeSelect = false
    focusRingType = .none
    // The preview keeps the keyboard: the list only shows the files.
    refusesFirstResponder = true
    usesAutomaticRowHeights = false

    dataSource = self
    delegate = self
    sizeLastColumnToFit()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  /// A scroll view showing the list on the background of a text preview.
  static func makeScrollView(filePaths: [String], frame: NSRect) -> NSScrollView {
    let scrollView = OverlayScrollView(frame: frame)
    scrollView.hasVerticalScroller = true
    scrollView.drawsBackground = true
    scrollView.backgroundColor = .textBackgroundColor
    scrollView.borderType = .noBorder
    scrollView.documentView = ItemPreviewFileListView(
      filePaths: filePaths,
      frame: NSRect(origin: .zero, size: frame.size)
    )
    return scrollView
  }

  // The rows are `rowSpacing` apart, and the first and the last one are
  // `edgeInset` from the edges of the list.
  private func topPadding(forRow row: Int) -> CGFloat {
    row == 0 ? Self.edgeInset : Self.rowSpacing / 2
  }

  private func bottomPadding(forRow row: Int) -> CGFloat {
    row == filePaths.count - 1 ? Self.edgeInset : Self.rowSpacing / 2
  }

  // MARK: - NSTableViewDataSource

  func numberOfRows(in tableView: NSTableView) -> Int {
    filePaths.count
  }

  // MARK: - NSTableViewDelegate

  func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
    topPadding(forRow: row) + Self.rowContentHeight + bottomPadding(forRow: row)
  }

  func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
    let rowView = tableView.makeView(withIdentifier: Self.rowIdentifier, owner: nil) as? ItemPreviewFileListRowView
      ?? ItemPreviewFileListRowView(identifier: Self.rowIdentifier)
    rowView.configure(filePath: filePaths[row], topPadding: topPadding(forRow: row))
    return rowView
  }

  func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
    false
  }
}

/// A file of the list: its icon, its name, and the folder it is in. The row
/// places its views by hand, so it adds nothing to Auto Layout.
final class ItemPreviewFileListRowView: NSView {
  private static let iconSize: CGFloat = 32
  private static let iconSpacing: CGFloat = 8
  private static let labelSpacing: CGFloat = 1

  private let iconView = NSImageView()
  private let nameField = NSTextField(labelWithString: "")
  private let pathField = NSTextField(labelWithString: "")
  private var topPadding: CGFloat = 0

  init(identifier: NSUserInterfaceItemIdentifier) {
    super.init(frame: .zero)
    self.identifier = identifier

    iconView.imageScaling = .scaleProportionallyUpOrDown

    nameField.font = .systemFont(ofSize: 13, weight: .medium)
    nameField.textColor = .labelColor
    nameField.lineBreakMode = .byTruncatingMiddle

    pathField.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
    pathField.textColor = .secondaryLabelColor
    pathField.lineBreakMode = .byTruncatingMiddle

    addSubview(iconView)
    addSubview(nameField)
    addSubview(pathField)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override var isFlipped: Bool {
    true
  }

  func configure(filePath: String, topPadding: CGFloat) {
    let fileURL = URL(fileURLWithPath: filePath)
    iconView.image = FileManager.default.fileExists(atPath: filePath)
      ? NSWorkspace.shared.icon(forFile: filePath)
      : NSImage(systemSymbolName: "questionmark.square.dashed", accessibilityDescription: nil)
    nameField.stringValue = fileURL.lastPathComponent
    pathField.stringValue = fileURL.deletingLastPathComponent().path
    toolTip = filePath
    self.topPadding = topPadding
    needsLayout = true
  }

  override func layout() {
    super.layout()

    let inset = ItemPreviewFileListView.edgeInset
    iconView.frame = NSRect(x: inset, y: topPadding, width: Self.iconSize, height: Self.iconSize)

    // The two lines are centered on the icon, and as wide as the row lets them be.
    let labelsX = iconView.frame.maxX + Self.iconSpacing
    let availableWidth = max(0, bounds.width - labelsX - inset)
    let nameHeight = nameField.intrinsicContentSize.height
    let pathHeight = pathField.intrinsicContentSize.height
    let labelsHeight = nameHeight + Self.labelSpacing + pathHeight
    let labelsY = (iconView.frame.midY - labelsHeight / 2).rounded()
    nameField.frame = NSRect(x: labelsX, y: labelsY, width: availableWidth, height: nameHeight)
    pathField.frame = NSRect(
      x: labelsX,
      y: nameField.frame.maxY + Self.labelSpacing,
      width: availableWidth,
      height: pathHeight
    )
  }
}
