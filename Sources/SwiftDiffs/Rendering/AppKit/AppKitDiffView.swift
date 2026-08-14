#if os(macOS)
  import AppKit
  import SwiftUI

  private func appKitDiffSourceFont() -> NSFont {
    NSFont.monospacedSystemFont(
      ofSize: NSFont.preferredFont(forTextStyle: .body, options: [:]).pointSize,
      weight: .regular
    )
  }

  internal struct AppKitDiffPalette {
    let options: RendererAccessibilityOptions

    var additionLine: NSColor {
      NSColor.systemGreen.withAlphaComponent(options.highContrast ? 0.22 : 0.16)
    }

    var deletionLine: NSColor {
      NSColor.systemRed.withAlphaComponent(options.highContrast ? 0.22 : 0.16)
    }

    var replacementLine: NSColor {
      NSColor.systemYellow.withAlphaComponent(options.highContrast ? 0.18 : 0.12)
    }

    var foldBackground: NSColor {
      options.highContrast ? NSColor.windowBackgroundColor : NSColor.controlBackgroundColor
    }

    var additionGutter: NSColor {
      NSColor.systemGreen.withAlphaComponent(options.highContrast ? 0.14 : 0.08)
    }

    var deletionGutter: NSColor {
      NSColor.systemRed.withAlphaComponent(options.highContrast ? 0.14 : 0.08)
    }

    var additionInline: NSColor {
      NSColor.systemGreen.withAlphaComponent(options.highContrast ? 0.42 : 0.28)
    }

    var deletionInline: NSColor {
      NSColor.systemRed.withAlphaComponent(options.highContrast ? 0.42 : 0.28)
    }

    var gutterBackground: NSColor {
      options.highContrast ? NSColor.windowBackgroundColor : NSColor.controlBackgroundColor
    }

    var gutterText: NSColor {
      options.highContrast ? NSColor.labelColor : NSColor.secondaryLabelColor
    }

    func rowBackground(for kind: DiffRowKind) -> NSColor? {
      switch kind {
      case .addition: return additionLine
      case .deletion: return deletionLine
      case .replacement: return replacementLine
      case .fold: return foldBackground
      default: return nil
      }
    }

    func gutterBackground(for kind: DiffRowKind) -> NSColor? {
      switch kind {
      case .addition: return additionGutter
      case .deletion: return deletionGutter
      default: return nil
      }
    }

    func inlineBackground(for role: InlineSpanRole) -> NSColor {
      role == .deletion ? deletionInline : additionInline
    }

    func applyInlineCue(
      to attributed: NSMutableAttributedString,
      range: NSRange,
      role: InlineSpanRole
    ) {
      guard options.differentiateWithoutColor else { return }
      if role == .deletion {
        attributed.addAttribute(
          .strikethroughStyle,
          value: NSUnderlineStyle.single.rawValue,
          range: range
        )
      } else {
        attributed.addAttribute(
          .underlineStyle,
          value: NSUnderlineStyle.single.rawValue,
          range: range
        )
      }
    }
  }

  internal struct AppKitCopyActions {
    let old: String?
    let new: String?

    static let none = Self(old: nil, new: nil)
  }

  private class AppKitDiffAccessibilityElement: NSAccessibilityElement {
    init(
      role: NSAccessibility.Role,
      frame: NSRect,
      label: String,
      value: String?,
      parent: AnyObject,
      identifier: String? = nil
    ) {
      super.init()
      setAccessibilityElement(true)
      setAccessibilityEnabled(true)
      setAccessibilityRole(role)
      setAccessibilityParent(parent)
      setAccessibilityFrameInParentSpace(frame)
      setAccessibilityLabel(label)
      if let value {
        setAccessibilityValue(value)
      }
      if let identifier {
        setAccessibilityIdentifier(identifier)
      }
    }
  }

  private final class AppKitDiffFoldAccessibilityElement: AppKitDiffAccessibilityElement {
    private let pressAction: () -> Void

    init(
      frame: NSRect,
      label: String,
      value: String,
      parent: AnyObject,
      identifier: String,
      pressAction: @escaping () -> Void,
      actions: [(name: String, action: () -> Void)]
    ) {
      self.pressAction = pressAction
      super.init(
        role: .button,
        frame: frame,
        label: label,
        value: value,
        parent: parent,
        identifier: identifier
      )
      setAccessibilityCustomActions(actions.map { action in
        NSAccessibilityCustomAction(name: action.name) {
          action.action()
          return true
        }
      })
    }

    override func accessibilityPerformPress() -> Bool {
      pressAction()
      return true
    }
  }

  internal struct AppKitDiffView: View {
    let document: DiffDocument
    let renderDocuments: DiffRenderDocuments
    let configuration: DiffConfiguration
    let expandedFoldIDs: Set<String>
    let onFoldToggle: (String, FoldAction) -> Void

    var body: some View {
      AppKitAdaptiveDiffRepresentable(
        unifiedDocument: renderDocuments.unified,
        sideBySideDocuments: (old: renderDocuments.old, new: renderDocuments.new),
        language: document.prepared.files.first?.language ?? .plainText,
        sideBySide: configuration.layout.resolved == .sideBySide,
        onFoldToggle: onFoldToggle,
        copyActions: AppKitCopyActions(
          old: completeSource(for: .old),
          new: completeSource(for: .new)
        )
      )
    }

    private func completeSource(for side: DiffSide) -> String? {
      let values = document.prepared.files.compactMap { file -> String? in
        switch side {
        case .old: return file.oldSource
        case .new: return file.newSource
        }
      }
      guard !values.isEmpty else { return nil }
      return values.joined(separator: "\n")
    }
  }

  internal struct AppKitTextViewRepresentable: NSViewRepresentable {
    let renderDocument: RenderDocument
    let language: DiffLanguage
    let pane: DiffSide
    let onFoldToggle: (String, FoldAction) -> Void
    let copyActions: AppKitCopyActions

    init(
      renderDocument: RenderDocument,
      language: DiffLanguage,
      pane: DiffSide,
      onFoldToggle: @escaping (String, FoldAction) -> Void,
      copyActions: AppKitCopyActions = .none
    ) {
      self.renderDocument = renderDocument
      self.language = language
      self.pane = pane
      self.onFoldToggle = onFoldToggle
      self.copyActions = copyActions
    }

    func makeNSView(context: Context) -> NSScrollView {
      let scrollView = AppKitScrollView(
        pane: pane,
        onFoldToggle: onFoldToggle,
        copyActions: copyActions
      )
      scrollView.apply(renderDocument: renderDocument, language: language)
      return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
      (nsView as? AppKitScrollView)?.apply(renderDocument: renderDocument, language: language)
    }
  }

  internal struct AppKitSplitDiffRepresentable: NSViewRepresentable {
    let documents: (old: RenderDocument, new: RenderDocument)
    let language: DiffLanguage
    let onFoldToggle: (String, FoldAction) -> Void
    let copyActions: AppKitCopyActions

    init(
      documents: (old: RenderDocument, new: RenderDocument),
      language: DiffLanguage,
      onFoldToggle: @escaping (String, FoldAction) -> Void,
      copyActions: AppKitCopyActions = .none
    ) {
      self.documents = documents
      self.language = language
      self.onFoldToggle = onFoldToggle
      self.copyActions = copyActions
    }

    func makeNSView(context: Context) -> AppKitSplitContainerView {
      let view = AppKitSplitContainerView(onFoldToggle: onFoldToggle, copyActions: copyActions)
      view.apply(documents: documents, language: language)
      return view
    }

    func updateNSView(_ nsView: AppKitSplitContainerView, context: Context) {
      nsView.apply(documents: documents, language: language, copyActions: copyActions)
    }
  }

  internal struct AppKitAdaptiveDiffRepresentable: NSViewRepresentable {
    let unifiedDocument: RenderDocument
    let sideBySideDocuments: (old: RenderDocument, new: RenderDocument)
    let language: DiffLanguage
    let sideBySide: Bool
    let onFoldToggle: (String, FoldAction) -> Void
    let copyActions: AppKitCopyActions

    init(
      unifiedDocument: RenderDocument,
      sideBySideDocuments: (old: RenderDocument, new: RenderDocument),
      language: DiffLanguage,
      sideBySide: Bool,
      onFoldToggle: @escaping (String, FoldAction) -> Void,
      copyActions: AppKitCopyActions = .none
    ) {
      self.unifiedDocument = unifiedDocument
      self.sideBySideDocuments = sideBySideDocuments
      self.language = language
      self.sideBySide = sideBySide
      self.onFoldToggle = onFoldToggle
      self.copyActions = copyActions
    }

    func makeNSView(context: Context) -> AppKitAdaptiveDiffContainerView {
      let view = AppKitAdaptiveDiffContainerView(
        onFoldToggle: onFoldToggle,
        copyActions: copyActions
      )
      view.apply(
        unifiedDocument: unifiedDocument,
        sideBySideDocuments: sideBySideDocuments,
        language: language,
        sideBySide: sideBySide,
        copyActions: copyActions
      )
      return view
    }

    func updateNSView(_ nsView: AppKitAdaptiveDiffContainerView, context: Context) {
      nsView.apply(
        unifiedDocument: unifiedDocument,
        sideBySideDocuments: sideBySideDocuments,
        language: language,
        sideBySide: sideBySide,
        copyActions: copyActions
      )
    }
  }

  @MainActor
  final class AppKitAdaptiveDiffContainerView: NSView {
    private let unifiedView: AppKitScrollView
    private let splitView: AppKitSplitContainerView
    private var activeSideBySide: Bool?

    var activeTextView: AppKitDiffTextView {
      activeSideBySide == true ? splitView.newTextView : unifiedView.diffTextView
    }

    init(
      onFoldToggle: @escaping (String, FoldAction) -> Void,
      copyActions: AppKitCopyActions = .none
    ) {
      unifiedView = AppKitScrollView(
        pane: .new,
        onFoldToggle: onFoldToggle,
        copyActions: copyActions
      )
      splitView = AppKitSplitContainerView(
        onFoldToggle: onFoldToggle,
        copyActions: copyActions
      )
      super.init(frame: .zero)
      unifiedView.setAccessibilityPresentationEnabled(false)
      splitView.setAccessibilityPresentationEnabled(false)
      configure()
    }

    required init?(coder: NSCoder) {
      unifiedView = AppKitScrollView(pane: .new)
      splitView = AppKitSplitContainerView(onFoldToggle: { _, _ in })
      super.init(coder: coder)
      unifiedView.setAccessibilityPresentationEnabled(false)
      splitView.setAccessibilityPresentationEnabled(false)
      configure()
    }

    func apply(
      unifiedDocument: RenderDocument,
      sideBySideDocuments: (old: RenderDocument, new: RenderDocument),
      language: DiffLanguage,
      sideBySide: Bool,
      copyActions: AppKitCopyActions = .none
    ) {
      let previousState: (document: RenderDocument, selection: NSRange, offset: NSPoint, lineHeight: CGFloat)?
      if let activeSideBySide {
        let source = activeSideBySide ? splitView.preferredTextView : unifiedView.diffTextView
        previousState = (
          source.renderDocument,
          source.selectedRange(),
          source.enclosingScrollView?.contentView.bounds.origin ?? .zero,
          source.renderedLineHeight
        )
      } else {
        previousState = nil
      }

      unifiedView.update(copyActions: copyActions)
      splitView.update(copyActions: copyActions)
      unifiedView.apply(renderDocument: unifiedDocument, language: language)
      splitView.apply(
        documents: sideBySideDocuments,
        language: language,
        copyActions: copyActions
      )

      if let activeSideBySide, activeSideBySide != sideBySide, let previousState {
        let target = sideBySide ? splitView.newTextView : unifiedView.diffTextView
        target.adoptState(
          from: previousState.document,
          selection: previousState.selection,
          offset: previousState.offset,
          sourceLineHeight: previousState.lineHeight
        )
      }

      activeSideBySide = sideBySide
      unifiedView.isHidden = sideBySide
      splitView.isHidden = !sideBySide
      unifiedView.setAccessibilityPresentationEnabled(!sideBySide)
      splitView.setAccessibilityPresentationEnabled(sideBySide)
      needsLayout = true
    }

    override func layout() {
      super.layout()
      unifiedView.frame = bounds
      splitView.frame = bounds
    }

    private func configure() {
      addSubview(unifiedView)
      addSubview(splitView)
      setAccessibilityIdentifier("swift-diffs-adaptive")
      setAccessibilityElement(false)
    }
  }

  @MainActor
  private final class AppKitScrollView: NSScrollView {
    let pane: DiffSide
    private let sideBySide: Bool
    let diffTextView: AppKitDiffTextView

    init(
      pane: DiffSide,
      onFoldToggle: ((String, FoldAction) -> Void)? = nil,
      allowsFoldActions: Bool = true,
      sideBySide: Bool = false,
      copyActions: AppKitCopyActions = .none
    ) {
      self.pane = pane
      self.sideBySide = sideBySide
      diffTextView = AppKitDiffTextView(
        pane: pane,
        onFoldToggle: allowsFoldActions ? onFoldToggle : nil,
        allowsFoldActions: allowsFoldActions,
        sideBySide: sideBySide,
        copyActions: copyActions
      )
      super.init(frame: .zero)
      configure()
    }

    required init?(coder: NSCoder) {
      pane = .new
      sideBySide = false
      diffTextView = AppKitDiffTextView(pane: .new, onFoldToggle: nil)
      super.init(coder: coder)
      configure()
    }

    func apply(renderDocument: RenderDocument, language: DiffLanguage) {
      diffTextView.apply(renderDocument: renderDocument, language: language)
    }

    func update(copyActions: AppKitCopyActions) {
      diffTextView.update(copyActions: copyActions)
    }

    func setAccessibilityPresentationEnabled(_ enabled: Bool) {
      setAccessibilityEnabled(enabled)
      diffTextView.setAccessibilityPresentationEnabled(enabled)
    }

    private func configure() {
      documentView = diffTextView
      hasVerticalScroller = true
      hasHorizontalScroller = true
      autohidesScrollers = true
      verticalScrollElasticity = sideBySide ? .none : .automatic
      horizontalScrollElasticity = sideBySide ? .none : .automatic
      borderType = .noBorder
      drawsBackground = false
      setAccessibilityLabel(pane == .old ? "Old source" : "New source")
      setAccessibilityIdentifier(pane == .old ? "swift-diffs-old-pane" : "swift-diffs-new-pane")
    }
  }

  @MainActor
  private final class AppKitGutterView: NSView {
    private let pane: DiffSide
    private let sideBySide: Bool
    private var font: NSFont
    private var renderDocument = RenderDocument(text: "", rows: [])
    private var lineHeight: CGFloat = 18
    private var baselineOffset: CGFloat = 13
    private var baselineAdjustment: CGFloat = 4
    private var topInset: CGFloat = 8
    private var gutterWidth: CGFloat = 48
    private var palette = AppKitDiffPalette(options: .normal)

    init(pane: DiffSide, sideBySide: Bool, font: NSFont) {
      self.pane = pane
      self.sideBySide = sideBySide
      self.font = font
      super.init(frame: .zero)
      setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
      pane = .new
      sideBySide = false
      font = appKitDiffSourceFont()
      super.init(coder: coder)
      setAccessibilityElement(false)
    }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(
      renderDocument: RenderDocument,
      lineHeight: CGFloat,
      baselineOffset: CGFloat,
      topInset: CGFloat,
      gutterWidth: CGFloat,
      font: NSFont,
      palette: AppKitDiffPalette
    ) {
      self.renderDocument = renderDocument
      self.lineHeight = lineHeight
      self.baselineOffset = baselineOffset
      self.topInset = topInset
      self.gutterWidth = gutterWidth
      self.font = font
      self.baselineAdjustment = ceil(font.ascender - font.capHeight)
      self.palette = palette
      needsDisplay = true
    }

    var fontForTesting: NSFont { font }
    var lineHeightForTesting: CGFloat { lineHeight }
    var baselineOffsetForTesting: CGFloat { baselineOffset }
    var baselineAdjustmentForTesting: CGFloat { baselineAdjustment }
    func baselineForTesting(rowIndex: Int) -> CGFloat {
      baseline(forRowAt: rowIndex)
    }

    private func baseline(forRowAt rowIndex: Int) -> CGFloat {
      // TextKit reports baselines in line-fragment coordinates. Convert that
      // origin to the gutter view before using NSString's baseline drawing API.
      topInset + CGFloat(rowIndex) * lineHeight + baselineOffset - lineHeight + baselineAdjustment
    }

    override func draw(_ dirtyRect: NSRect) {
      palette.gutterBackground.setFill()
      NSRect(x: 0, y: dirtyRect.minY, width: gutterWidth, height: dirtyRect.height).fill()

      let attributes: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: palette.gutterText,
      ]
      let first = max(0, Int((dirtyRect.minY - topInset) / lineHeight) - 1)
      let last = min(
        renderDocument.rows.count, Int((dirtyRect.maxY - topInset) / lineHeight) + 2)
      guard first < last else { return }

      for index in first..<last {
        let row = renderDocument.rows[index]
        let value = GutterPresentation.lineNumber(
          for: row,
          pane: pane,
          sideBySide: sideBySide
        ).map(String.init) ?? ""
        let marker: String
        switch row.kind {
        case .addition: marker = "+"
        case .deletion: marker = "−"
        case .replacement: marker = "•"
        default: marker = ""
        }
        let baseline = baseline(forRowAt: index)
        if !marker.isEmpty {
          marker.draw(at: NSPoint(x: 6, y: baseline), withAttributes: attributes)
        }
        guard !value.isEmpty else { continue }
        let valueWidth = value.size(withAttributes: attributes).width
        value.draw(
          at: NSPoint(x: gutterWidth - 8 - valueWidth, y: baseline),
          withAttributes: attributes
        )
      }
    }
  }

  @MainActor
  final class AppKitDiffTextView: NSTextView {
    private let pane: DiffSide
    private let sideBySide: Bool
    private let onFoldToggle: ((String, FoldAction) -> Void)?
    private let allowsFoldActions: Bool
    private var accessibilityPresentationEnabled = true
    private var copyActions: AppKitCopyActions
    private(set) var renderDocument = RenderDocument(text: "", rows: [])
    private(set) var language: DiffLanguage = .plainText
    private var lineHeight: CGFloat = 18
    fileprivate var renderedLineHeight: CGFloat { lineHeight }
    private var gutterWidth: CGFloat = 48
    private let tokenCache = SyntaxTokenCache()
    private var tokenizationTask: Task<Void, Never>?
    private var renderRevision = 0
    private var lastTokenizationKey: String?
    private var boundsObserver: NSObjectProtocol?
    private var accessibilityObserver: NSObjectProtocol?
    private var accessibilityOptions = RendererAccessibilityOptions.normal
    private var appliedTokens: [String: (range: UTF16Range, tokens: [DiffToken])] = [:]
    private var accessibilityRowElements: [NSAccessibilityElement] = []
    private var gutterView: AppKitGutterView?
    private var gutterWidthConstraint: NSLayoutConstraint?
    private(set) var lastTokenizationRowIDs: [String] = []
    private(set) var tokenizationRequestCount = 0

    init(
      pane: DiffSide,
      onFoldToggle: ((String, FoldAction) -> Void)? = nil,
      allowsFoldActions: Bool = true,
      sideBySide: Bool = false,
      copyActions: AppKitCopyActions = .none
    ) {
      self.pane = pane
      self.sideBySide = sideBySide
      self.onFoldToggle = onFoldToggle
      self.allowsFoldActions = allowsFoldActions
      self.copyActions = copyActions
      let contentStorage = NSTextContentStorage()
      let layoutManager = NSTextLayoutManager()
      contentStorage.addTextLayoutManager(layoutManager)
      let textContainer = NSTextContainer(
        size: NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
      )
      layoutManager.textContainer = textContainer
      super.init(frame: .zero, textContainer: textContainer)
      configure()
    }

    required override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
      pane = .new
      sideBySide = false
      onFoldToggle = nil
      allowsFoldActions = true
      copyActions = .none
      super.init(frame: frameRect, textContainer: container)
      configure()
    }

    required init?(coder: NSCoder) {
      pane = .new
      sideBySide = false
      onFoldToggle = nil
      allowsFoldActions = true
      copyActions = .none
      super.init(coder: coder)
      configure()
    }

    isolated deinit {
      tokenizationTask?.cancel()
      if let boundsObserver {
        NotificationCenter.default.removeObserver(boundsObserver)
      }
      if let accessibilityObserver {
        NotificationCenter.default.removeObserver(accessibilityObserver)
      }
    }

    // Host tests exercise the accessibility repaint without changing global
    // display settings or depending on an accessibility audit harness.
    internal func applyAccessibilityOptionsForTesting(
      _ options: RendererAccessibilityOptions
    ) {
      guard !renderDocument.rows.isEmpty else {
        accessibilityOptions = options
        return
      }
      reapplyPalette(options)
    }

    internal var gutterFrameForTesting: NSRect {
      gutterView?.frame ?? .zero
    }

    internal var gutterFontForTesting: NSFont? {
      gutterView?.fontForTesting
    }

    internal var gutterLineHeightForTesting: CGFloat? {
      gutterView?.lineHeightForTesting
    }

    internal var gutterBaselineOffsetForTesting: CGFloat? {
      gutterView?.baselineOffsetForTesting
    }

    internal var gutterBaselineAdjustmentForTesting: CGFloat? {
      gutterView?.baselineAdjustmentForTesting
    }

    internal func gutterBaselineForTesting(rowIndex: Int) -> CGFloat? {
      gutterView?.baselineForTesting(rowIndex: rowIndex)
    }

    func apply(renderDocument: RenderDocument, language: DiffLanguage) {
      let nextAccessibilityOptions = currentAccessibilityOptions
      if !self.renderDocument.rows.isEmpty,
        self.renderDocument == renderDocument,
        self.language == language {
        if nextAccessibilityOptions != accessibilityOptions {
          reapplyPalette(nextAccessibilityOptions)
        } else {
          // Appearance changes resolve dynamic system colors without changing
          // source geometry or the visible token set.
          needsDisplay = true
        }
        return
      }
      let previousDocument = self.renderDocument
      let previousSelection = selectedRange()
      let previousOffset = enclosingScrollView?.contentView.bounds.origin ?? .zero
      let previousLineHeight = lineHeight
      renderRevision &+= 1
      tokenizationTask?.cancel()
      tokenizationTask = nil
      lastTokenizationKey = nil
      appliedTokens.removeAll(keepingCapacity: true)
      self.renderDocument = renderDocument
      self.language = language
      accessibilityOptions = nextAccessibilityOptions
      let font = sourceFont
      lineHeight = defaultLineHeight(for: font)
      baselineOffset = defaultBaselineOffset(for: font)
      updateGutterWidth(using: font)
      let palette = AppKitDiffPalette(options: accessibilityOptions)
      let attributed = makeAttributedString(font: font, palette: palette)
      let textStorageSignpost = DiffSignposts.begin("text-storage commit")
      textStorage?.setAttributedString(attributed)
      DiffSignposts.end("text-storage commit", textStorageSignpost)
      restoreSelection(
        previousSelection,
        from: previousDocument,
        to: renderDocument
      )
      restoreViewport(
        previousOffset,
        from: previousDocument,
        to: renderDocument,
        previousLineHeight: previousLineHeight
      )
      let viewportSignpost = DiffSignposts.begin("initial viewport layout")
      layoutSubtreeIfNeeded()
      DiffSignposts.end("initial viewport layout", viewportSignpost)
      let textMetrics = measuredTextMetrics(fallbackFont: font)
      lineHeight = textMetrics.lineHeight
      baselineOffset = textMetrics.baselineOffset
      gutterView?.update(
        renderDocument: renderDocument,
        lineHeight: lineHeight,
        baselineOffset: baselineOffset,
        topInset: textContainerOrigin.y,
        gutterWidth: gutterWidth,
        font: font,
        palette: palette
      )
      setAccessibilityLabel(pane == .old ? "Old source" : "New source")
      setAccessibilityValue(
        renderDocument.rows
          .filter { $0.kind != .placeholder }
          .map(accessibilityText)
          .joined(separator: "\n")
      )
      rebuildAccessibilityChildren()
      needsDisplay = true
      scheduleVisibleTokenization()
    }

    private var currentAccessibilityOptions: RendererAccessibilityOptions {
      RendererAccessibilityOptions(
        highContrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast,
        differentiateWithoutColor:
          NSWorkspace.shared.accessibilityDisplayShouldDifferentiateWithoutColor,
        reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
      )
    }

    private func reapplyPalette(_ options: RendererAccessibilityOptions) {
      let previousSelection = selectedRange()
      let previousOffset = enclosingScrollView?.contentView.bounds.origin ?? .zero
      accessibilityOptions = options
      let font = sourceFont
      let palette = AppKitDiffPalette(options: options)
      let attributed = makeAttributedString(font: font, palette: palette)
      textStorage?.setAttributedString(attributed)
      gutterView?.update(
        renderDocument: renderDocument,
        lineHeight: lineHeight,
        baselineOffset: baselineOffset,
        topInset: textContainerOrigin.y,
        gutterWidth: gutterWidth,
        font: font,
        palette: palette
      )
      setSelectedRange(previousSelection)
      enclosingScrollView?.contentView.setBoundsOrigin(previousOffset)
      needsDisplay = true
    }

    private func makeAttributedString(
      font: NSFont,
      palette: AppKitDiffPalette
    ) -> NSMutableAttributedString {
      let attributed = NSMutableAttributedString(
        string: renderDocument.text,
        attributes: [
          .font: font,
          .foregroundColor: NSColor.labelColor,
        ]
      )
      for row in renderDocument.rows {
        let range = NSRange(location: row.range.location, length: row.range.length)
        guard range.location + range.length <= attributed.length else { continue }
        if let background = palette.rowBackground(for: row.kind) {
          attributed.addAttribute(.backgroundColor, value: background, range: range)
        }
        for span in row.inlineSpans {
          guard row.range.length > 0, span.range.length > 0 else { continue }
          let spanLocation = min(span.range.location, row.range.length - 1)
          let inlineRange = NSRange(
            location: row.range.location + spanLocation,
            length: min(span.range.length, row.range.length - spanLocation)
          )
          guard inlineRange.location + inlineRange.length <= attributed.length else { continue }
          attributed.addAttribute(
            .backgroundColor,
            value: palette.inlineBackground(for: span.role),
            range: inlineRange
          )
          palette.applyInlineCue(to: attributed, range: inlineRange, role: span.role)
        }
      }
      for entry in appliedTokens.values {
        for token in entry.tokens {
          let tokenRange = NSRange(
            location: entry.range.location + token.range.location,
            length: token.range.length
          )
          guard tokenRange.location + tokenRange.length <= attributed.length else { continue }
          attributed.addAttribute(
            .foregroundColor,
            value: color(for: token.kind),
            range: tokenRange
          )
        }
      }
      return attributed
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let boundsObserver {
        NotificationCenter.default.removeObserver(boundsObserver)
        self.boundsObserver = nil
      }
      if window == nil {
        if let accessibilityObserver {
          NotificationCenter.default.removeObserver(accessibilityObserver)
          self.accessibilityObserver = nil
        }
      } else if accessibilityObserver == nil {
        accessibilityObserver = NotificationCenter.default.addObserver(
          forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
          object: nil,
          queue: .main
        ) { [weak self] _ in
          Task { @MainActor [weak self] in
            self?.refreshAccessibilityOptions()
          }
        }
      }
      if let clipView = enclosingScrollView?.contentView {
        clipView.postsBoundsChangedNotifications = true
        boundsObserver = NotificationCenter.default.addObserver(
          forName: NSView.boundsDidChangeNotification,
          object: clipView,
          queue: .main
        ) { [weak self] _ in
          Task { @MainActor [weak self] in
            guard let self else { return }
            self.rebuildAccessibilityFrames()
            self.scheduleVisibleTokenization()
          }
        }
      }
      scheduleVisibleTokenization()
    }

    private func refreshAccessibilityOptions() {
      let options = currentAccessibilityOptions
      guard options != accessibilityOptions else { return }
      guard !renderDocument.rows.isEmpty else {
        accessibilityOptions = options
        return
      }
      reapplyPalette(options)
    }

    override func draw(_ dirtyRect: NSRect) {
      rebuildAccessibilityFrames()
      drawRowBackgrounds(in: dirtyRect)
      super.draw(dirtyRect)
    }

    override func mouseDown(with event: NSEvent) {
      let point = convert(event.locationInWindow, from: nil)
      let documentY = point.y + bounds.origin.y
      let index = Int((documentY - textContainerInset.height) / lineHeight)
      if renderDocument.rows.indices.contains(index), renderDocument.rows[index].kind == .fold {
        onFoldToggle?(renderDocument.rows[index].id, .toggle)
        return
      }
      super.mouseDown(with: event)
    }

    override func keyDown(with event: NSEvent) {
      let character = event.charactersIgnoringModifiers
      let index = selectedRowIndex()
      if (character == " " || character == "\r"), renderDocument.rows.indices.contains(index),
        renderDocument.rows[index].kind == .fold {
        onFoldToggle?(renderDocument.rows[index].id, .toggle)
        return
      }
      super.keyDown(with: event)
    }

    override func copy(_ sender: Any?) {
      let value = copiedSource(for: selectedRange())
      guard !value.isEmpty else { return }
      PlatformClipboard.copy(value)
    }

    func update(copyActions: AppKitCopyActions) {
      self.copyActions = copyActions
    }

    override func menu(for event: NSEvent) -> NSMenu? {
      let menu = super.menu(for: event) ?? NSMenu()
      let actions = [
        (title: "Copy old file", value: copyActions.old, identifier: "swift-diffs-copy-old"),
        (title: "Copy new file", value: copyActions.new, identifier: "swift-diffs-copy-new"),
      ].compactMap { action -> (title: String, value: String, identifier: String)? in
        guard let value = action.value else { return nil }
        return (action.title, value, action.identifier)
      }
      guard !actions.isEmpty else { return menu }
      if !menu.items.isEmpty {
        menu.addItem(.separator())
      }
      for action in actions {
        let item = NSMenuItem(
          title: action.title,
          action: #selector(copyCompleteFile(_:)),
          keyEquivalent: ""
        )
        item.target = self
        item.identifier = NSUserInterfaceItemIdentifier(action.identifier)
        item.representedObject = action.value
        menu.addItem(item)
      }
      return menu
    }

    @objc private func copyCompleteFile(_ sender: NSMenuItem) {
      guard let value = sender.representedObject as? String else { return }
      PlatformClipboard.copy(value)
    }

    private func configure() {
      isEditable = false
      isSelectable = true
      isRichText = false
      usesFontPanel = false
      allowsUndo = false
      isAutomaticQuoteSubstitutionEnabled = false
      isAutomaticDashSubstitutionEnabled = false
      isAutomaticTextReplacementEnabled = false
      isAutomaticSpellingCorrectionEnabled = false
      isContinuousSpellCheckingEnabled = false
      isGrammarCheckingEnabled = false
      isHorizontallyResizable = true
      isVerticallyResizable = true
      maxSize = NSSize(
        width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
      minSize = NSSize(width: 0, height: 0)
      textContainerInset = NSSize(width: gutterWidth + 8, height: 8)
      textContainer?.lineFragmentPadding = 0
      textContainer?.lineBreakMode = .byClipping
      textContainer?.widthTracksTextView = false
      textContainer?.size = NSSize(width: 1_000_000, height: 1_000_000)
      if let textLayoutManager {
        textLayoutManager.limitsLayoutForSuspiciousContents = true
        textLayoutManager.usesHyphenation = false
      }
      let gutterView = AppKitGutterView(
        pane: pane,
        sideBySide: sideBySide,
        font: sourceFont
      )
      self.gutterView = gutterView
      gutterView.translatesAutoresizingMaskIntoConstraints = false
      addSubview(gutterView)
      let widthConstraint = gutterView.widthAnchor.constraint(equalToConstant: gutterWidth)
      gutterWidthConstraint = widthConstraint
      NSLayoutConstraint.activate([
        gutterView.leadingAnchor.constraint(equalTo: leadingAnchor),
        gutterView.topAnchor.constraint(equalTo: topAnchor),
        gutterView.bottomAnchor.constraint(equalTo: bottomAnchor),
        widthConstraint,
      ])
      setAccessibilityIdentifier(pane == .old ? "swift-diffs-old-pane" : "swift-diffs-new-pane")
    }

    private func updateGutterWidth(using font: NSFont) {
      let maximumLine = renderDocument.rows
        .flatMap { [$0.oldLine, $0.newLine].compactMap { $0 } }
        .max() ?? 0
      let numberWidth = String(maximumLine)
        .size(withAttributes: [.font: font])
        .width
      gutterWidth = max(48, ceil(numberWidth + 32))
      textContainerInset = NSSize(width: gutterWidth + 8, height: textContainerInset.height)
      gutterWidthConstraint?.constant = gutterWidth
    }

    private var baselineOffset: CGFloat = 13

    private func defaultLineHeight(for font: NSFont) -> CGFloat {
      ceil(font.ascender - font.descender + font.leading)
    }

    private func defaultBaselineOffset(for font: NSFont) -> CGFloat {
      ceil(font.ascender)
    }

    private func measuredTextMetrics(fallbackFont: NSFont) -> (lineHeight: CGFloat, baselineOffset: CGFloat) {
      let fallback = (
        lineHeight: defaultLineHeight(for: fallbackFont),
        baselineOffset: defaultBaselineOffset(for: fallbackFont)
      )
      guard let textLayoutManager,
        let row = renderDocument.rows.first(where: { $0.range.length > 0 }),
        let textRange = textRange(for: row)
      else {
        return fallback
      }

      textLayoutManager.ensureLayout(for: textRange)
      var measured: (lineHeight: CGFloat, baselineOffset: CGFloat)?
      textLayoutManager.enumerateTextSegments(in: textRange, type: .standard, options: []) { _, frame, baseline, _ in
        measured = (lineHeight: frame.height, baselineOffset: baseline)
        return false
      }
      return measured ?? fallback
    }

    private func textRange(for row: RenderRow) -> NSTextRange? {
      guard let textContentStorage else { return nil }
      let documentStart = textContentStorage.documentRange.location
      guard let start = textContentStorage.location(
        documentStart,
        offsetBy: row.range.location
      ), let end = textContentStorage.location(
        documentStart,
        offsetBy: NSMaxRange(NSRange(location: row.range.location, length: row.range.length))
      ) else {
        return nil
      }
      return NSTextRange(location: start, end: end)
    }

    private var sourceFont: NSFont {
      appKitDiffSourceFont()
    }

    private func rebuildAccessibilityChildren() {
      guard accessibilityPresentationEnabled else {
        accessibilityRowElements.removeAll(keepingCapacity: true)
        setAccessibilityChildren([])
        return
      }
      accessibilityRowElements = renderDocument.rows.enumerated().compactMap { (index, row) -> NSAccessibilityElement? in
        guard row.kind != .placeholder, allowsFoldActions || row.kind != .fold else { return nil }
        let frame = accessibilityFrame(for: index)
        let label = accessibilityLabel(for: row)
        if row.kind == .fold, allowsFoldActions {
          let actions = foldActions(for: row)
          let foldToggle = onFoldToggle
          return AppKitDiffFoldAccessibilityElement(
            frame: frame,
            label: label,
            value: row.text,
            parent: self,
            identifier: "swift-diffs-row-\(row.id)",
            pressAction: { foldToggle?(row.id, .toggle) },
            actions: actions.map { action in
              let foldAction = action.action
              return (name: action.name, action: { foldToggle?(row.id, foldAction) })
            }
          )
        }
        let element = AppKitDiffAccessibilityElement(
          role: .group,
          frame: frame,
          label: label,
          value: row.text.isEmpty ? nil : row.text,
          parent: self,
          identifier: "swift-diffs-row-\(row.id)"
        )
    if row.kind == .fileHeader || row.kind == .hunkHeader {
      if #available(macOS 26.0, *) {
        element.setAccessibilityRole(.headingRole)
      } else {
        element.setAccessibilityRoleDescription("heading")
      }
        }
        return element
      }
      setAccessibilityChildren(accessibilityRowElements)
    }

    func setAccessibilityPresentationEnabled(_ enabled: Bool) {
      accessibilityPresentationEnabled = enabled
      setAccessibilityEnabled(enabled)
      rebuildAccessibilityChildren()
    }

    private func foldActions(for row: RenderRow) -> [(name: String, action: FoldAction)] {
      switch row.foldPresentation {
      case let .collapsed(hiddenCount):
        var actions: [(String, FoldAction)] = [("Expand", .expandAll)]
        if hiddenCount >= 20 {
          actions.append(("Expand 20 lines", .expandLines(20)))
        }
        return actions
      case let .partiallyExpanded(_, remainingCount):
        var actions: [(String, FoldAction)] = [("Expand", .expandAll)]
        if remainingCount >= 20 {
          actions.append(("Expand 20 lines", .expandLines(20)))
        }
        actions.append(("Collapse", .collapse))
        return actions
      case .expanded:
        return [("Collapse", .collapse)]
      case nil:
        return [("Expand", .expandAll)]
      }
    }

    private func rebuildAccessibilityFrames() {
      guard accessibilityRowElements.count == renderDocument.rows.filter({ row in
        row.kind != .placeholder && (allowsFoldActions || row.kind != .fold)
      }).count
      else {
        rebuildAccessibilityChildren()
        return
      }
      var elementIndex = 0
      for (rowIndex, row) in renderDocument.rows.enumerated()
      where row.kind != .placeholder && (allowsFoldActions || row.kind != .fold) {
        accessibilityRowElements[elementIndex].setAccessibilityFrameInParentSpace(
          accessibilityFrame(for: rowIndex)
        )
        elementIndex += 1
      }
    }

    private func accessibilityFrame(for rowIndex: Int) -> NSRect {
      let visibleRowIndex = renderDocument.rows.prefix(rowIndex).reduce(into: 0) { count, row in
        if row.kind != .placeholder {
          count += 1
        }
      }
      let visualY = textContainerInset.height + CGFloat(visibleRowIndex) * lineHeight
        - (enclosingScrollView?.contentView.bounds.origin.y ?? 0)
      // Accessibility parent coordinates use the unflipped AppKit orientation,
      // even though this text view draws in a flipped coordinate system.
      let y = bounds.maxY - visualY - lineHeight
      return NSRect(
        x: 0,
        y: y,
        width: bounds.width,
        height: lineHeight
      )
    }

    private func selectedRowIndex() -> Int {
      guard !renderDocument.rows.isEmpty else { return 0 }
      let position = max(0, selectedRange().location)
      return min(
        renderDocument.rows.count - 1,
        renderDocument.rows.firstIndex { position <= $0.range.end } ?? renderDocument.rows.count - 1
      )
    }

    func scheduleVisibleTokenization() {
      let viewportBounds = enclosingScrollView?.contentView.bounds ?? bounds
      let first = max(0, Int((viewportBounds.minY - textContainerInset.height) / lineHeight) - 8)
      let last = min(
        renderDocument.rows.count,
        Int((viewportBounds.maxY - textContainerInset.height) / lineHeight) + 9
      )
      guard first < last else { return }
      let visibleRows = renderDocument.rows[first..<last].map {
        (id: $0.id, range: $0.range, text: $0.text, language: $0.language)
      }
      lastTokenizationRowIDs = visibleRows.map(\.id)
      tokenizationRequestCount += 1
      let key = "\(renderRevision)|" + visibleRows.map(\.id).joined(separator: ",")
      guard key != lastTokenizationKey else { return }
      lastTokenizationKey = key
      tokenizationTask?.cancel()
      tokenizationTask = nil
      let revision = renderRevision
      let cache = tokenCache
      tokenizationTask = Task { [weak self] in
        let tokenizationSignpost = DiffSignposts.begin("visible tokenization")
        defer { DiffSignposts.end("visible tokenization", tokenizationSignpost) }
        var tokenized: [(id: String, range: UTF16Range, tokens: [DiffToken])] = []
        tokenized.reserveCapacity(visibleRows.count)
        for row in visibleRows {
          guard !Task.isCancelled else { return }
          let tokens = await cache.tokens(for: row.text, language: row.language)
          tokenized.append((id: row.id, range: row.range, tokens: tokens))
        }
        guard !Task.isCancelled, let self, self.renderRevision == revision,
          self.lastTokenizationKey == key
        else { return }
        self.applyVisibleTokens(tokenized)
        if self.renderRevision == revision, self.lastTokenizationKey == key {
          self.tokenizationTask = nil
        }
      }
    }

    private func applyVisibleTokens(
      _ rows: [(id: String, range: UTF16Range, tokens: [DiffToken])]
    ) {
      guard let textStorage else { return }
      for row in rows {
        appliedTokens[row.id] = (range: row.range, tokens: row.tokens)
        for token in row.tokens {
          let tokenRange = NSRange(
            location: row.range.location + token.range.location,
            length: token.range.length
          )
          guard tokenRange.location + tokenRange.length <= textStorage.length else { continue }
          textStorage.addAttribute(
            .foregroundColor, value: color(for: token.kind), range: tokenRange)
        }
      }
      needsDisplay = true
    }

    private func restoreSelection(
      _ previousSelection: NSRange,
      from previousDocument: RenderDocument,
      to nextDocument: RenderDocument
    ) {
      guard previousSelection.location != NSNotFound,
        let mapped = RenderDocumentMapping.mapRange(
          UTF16Range(location: previousSelection.location, length: previousSelection.length),
          from: previousDocument.rows,
          to: nextDocument.rows
        )
      else {
        setSelectedRange(NSRange(location: 0, length: 0))
        return
      }
      setSelectedRange(NSRange(location: mapped.location, length: mapped.length))
    }

    private func restoreViewport(
      _ previousOffset: NSPoint,
      from previousDocument: RenderDocument,
      to nextDocument: RenderDocument,
      previousLineHeight: CGFloat
    ) {
      guard !previousDocument.rows.isEmpty, !nextDocument.rows.isEmpty else { return }
      let previousIndex = min(
        previousDocument.rows.count - 1,
        max(0, Int((previousOffset.y - textContainerInset.height) / max(previousLineHeight, 1)))
      )
      let previousRow = previousDocument.rows[previousIndex]
      let mappedOffset = RenderDocumentMapping.mapOffset(
        previousRow.range.location,
        from: previousDocument.rows,
        to: nextDocument.rows,
        preferEnd: false
      ) ?? nextDocument.rows[0].range.location
      let nextIndex = nextDocument.rows.firstIndex { $0.range.location == mappedOffset } ?? 0
      let fractionalOffset = previousOffset.y
        - (textContainerInset.height + CGFloat(previousIndex) * max(previousLineHeight, 1))
      let nextY = textContainerInset.height + CGFloat(nextIndex) * lineHeight + fractionalOffset
      enclosingScrollView?.contentView.setBoundsOrigin(
        NSPoint(x: previousOffset.x, y: max(0, nextY))
      )
    }

    fileprivate func adoptState(
      from sourceDocument: RenderDocument,
      selection: NSRange,
      offset: NSPoint,
      sourceLineHeight: CGFloat
    ) {
      if selection.location != NSNotFound,
        let mapped = RenderDocumentMapping.mapRange(
          UTF16Range(location: selection.location, length: selection.length),
          from: sourceDocument.rows,
          to: renderDocument.rows
        ) {
        setSelectedRange(NSRange(location: mapped.location, length: mapped.length))
      } else {
        setSelectedRange(NSRange(location: 0, length: 0))
      }

      guard !sourceDocument.rows.isEmpty, !renderDocument.rows.isEmpty else { return }
      let sourceIndex = min(
        sourceDocument.rows.count - 1,
        max(0, Int((offset.y - textContainerInset.height) / max(sourceLineHeight, 1)))
      )
      let sourceRow = sourceDocument.rows[sourceIndex]
      let mappedOffset = RenderDocumentMapping.mapOffset(
        sourceRow.range.location,
        from: sourceDocument.rows,
        to: renderDocument.rows,
        preferEnd: false
      ) ?? renderDocument.rows[0].range.location
      let targetIndex = renderDocument.rows.firstIndex { $0.range.location == mappedOffset } ?? 0
      let fractionalOffset = offset.y
        - (textContainerInset.height + CGFloat(sourceIndex) * max(sourceLineHeight, 1))
      let targetY = max(
        0,
        textContainerInset.height + CGFloat(targetIndex) * lineHeight + fractionalOffset
      )
      enclosingScrollView?.contentView.setBoundsOrigin(NSPoint(x: offset.x, y: targetY))
    }

    private func drawRowBackgrounds(in rect: NSRect) {
      let palette = AppKitDiffPalette(options: accessibilityOptions)
      let first = max(0, Int((rect.minY - textContainerInset.height) / lineHeight) - 1)
      let last = min(
        renderDocument.rows.count, Int((rect.maxY - textContainerInset.height) / lineHeight) + 2)
      guard first < last else { return }
      for index in first..<last {
        let row = renderDocument.rows[index]
        let color = palette.gutterBackground(for: row.kind)
        guard let color else { continue }
        color.setFill()
        NSRect(
          x: bounds.minX,
          y: textContainerInset.height + CGFloat(index) * lineHeight,
          width: bounds.width,
          height: lineHeight
        ).fill()
      }
    }

    private func copiedSource(for selectedRange: NSRange) -> String {
      RenderCopyProjection.source(
        from: renderDocument,
        selection: UTF16Range(location: selectedRange.location, length: selectedRange.length)
      ) ?? ""
    }

    private func accessibilityLabel(for row: RenderRow) -> String {
      let role: String
      switch row.kind {
      case .addition: role = "added"
      case .deletion: role = "removed"
      case .context: role = "unchanged"
      case .fold:
        switch row.foldPresentation {
        case .expanded:
          role = "expanded context"
        case .partiallyExpanded:
          role = "partially expanded context"
        case .collapsed, nil:
          role = "collapsed context"
        }
      default: role = row.kind.rawValue
      }
      let oldLine = row.oldLine.map { "old line \($0)" }
      let newLine = row.newLine.map { "new line \($0)" }
      return [role, oldLine, newLine].compactMap { $0 }
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }

    private func accessibilityText(_ row: RenderRow) -> String {
      [accessibilityLabel(for: row), row.text]
        .filter { !$0.isEmpty }
        .joined(separator: ", ")
    }

    private func color(for kind: TokenKind) -> NSColor {
      NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        switch kind {
        case .keyword:
          return NSColor(
            calibratedRed: isDark ? 0.82 : 0.25,
            green: isDark ? 0.61 : 0.05,
            blue: isDark ? 1.0 : 0.40,
            alpha: 1
          )
        case .string:
          return NSColor(
            calibratedRed: isDark ? 1.0 : 0.58,
            green: isDark ? 0.48 : 0.06,
            blue: isDark ? 0.45 : 0.06,
            alpha: 1
          )
        case .number:
          return NSColor(
            calibratedRed: isDark ? 1.0 : 0.50,
            green: isDark ? 0.70 : 0.22,
            blue: isDark ? 0.36 : 0.03,
            alpha: 1
          )
        case .comment:
          return NSColor(
            calibratedWhite: isDark ? 0.70 : 0.32,
            alpha: 1
          )
        case .type:
          return NSColor(
            calibratedRed: isDark ? 0.48 : 0.0,
            green: isDark ? 0.78 : 0.16,
            blue: isDark ? 1.0 : 0.52,
            alpha: 1
          )
        case .property:
          return NSColor(
            calibratedRed: isDark ? 0.34 : 0.0,
            green: isDark ? 0.83 : 0.22,
            blue: isDark ? 0.76 : 0.22,
            alpha: 1
          )
        case .punctuation:
          return isDark ? .secondaryLabelColor : NSColor(calibratedWhite: 0.32, alpha: 1)
        case .directive:
          return NSColor(
            calibratedRed: isDark ? 1.0 : 0.54,
            green: isDark ? 0.55 : 0.05,
            blue: isDark ? 0.80 : 0.37,
            alpha: 1
          )
        case .identifier, .plain:
          return .labelColor
        }
      }
    }
  }

  @MainActor
  final class AppKitSplitContainerView: NSView {
    private let oldScrollView: AppKitScrollView
    private let newScrollView: AppKitScrollView
    private let divider = NSView()
    private var synchronizing = false

    var oldTextView: AppKitDiffTextView { oldScrollView.diffTextView }

    var newTextView: AppKitDiffTextView { newScrollView.diffTextView }

    fileprivate var preferredTextView: AppKitDiffTextView {
      if newScrollView.diffTextView.selectedRange().length > 0
        || newScrollView.diffTextView.window?.firstResponder === newScrollView.diffTextView {
        return newScrollView.diffTextView
      }
      return oldScrollView.diffTextView
    }

    init(
      onFoldToggle: @escaping (String, FoldAction) -> Void,
      copyActions: AppKitCopyActions = .none
    ) {
      oldScrollView = AppKitScrollView(
        pane: .old,
        onFoldToggle: onFoldToggle,
        allowsFoldActions: false,
        sideBySide: true,
        copyActions: copyActions
      )
      newScrollView = AppKitScrollView(
        pane: .new,
        onFoldToggle: onFoldToggle,
        sideBySide: true,
        copyActions: copyActions
      )
      super.init(frame: .zero)
      configure()
    }

    required init?(coder: NSCoder) {
      oldScrollView = AppKitScrollView(
        pane: .old,
        onFoldToggle: nil,
        allowsFoldActions: false,
        sideBySide: true
      )
      newScrollView = AppKitScrollView(pane: .new, onFoldToggle: nil, sideBySide: true)
      super.init(coder: coder)
      configure()
    }

    func apply(
      documents: (old: RenderDocument, new: RenderDocument),
      language: DiffLanguage,
      copyActions: AppKitCopyActions = .none
    ) {
      update(copyActions: copyActions)
      oldScrollView.apply(renderDocument: documents.old, language: language)
      newScrollView.apply(renderDocument: documents.new, language: language)
    }

    func update(copyActions: AppKitCopyActions) {
      oldScrollView.update(copyActions: copyActions)
      newScrollView.update(copyActions: copyActions)
    }

    func setAccessibilityPresentationEnabled(_ enabled: Bool) {
      setAccessibilityEnabled(enabled)
      oldScrollView.setAccessibilityPresentationEnabled(enabled)
      newScrollView.setAccessibilityPresentationEnabled(enabled)
    }

    override func layout() {
      super.layout()
      let halfWidth = bounds.width / 2
      oldScrollView.frame = NSRect(x: 0, y: 0, width: halfWidth - 1, height: bounds.height)
      divider.frame = NSRect(x: halfWidth - 1, y: 0, width: 2, height: bounds.height)
      newScrollView.frame = NSRect(
        x: halfWidth + 1, y: 0, width: halfWidth - 1, height: bounds.height)
    }

    private func configure() {
      addSubview(oldScrollView)
      addSubview(newScrollView)
      addSubview(divider)
      divider.wantsLayer = true
      divider.layer?.backgroundColor = NSColor.separatorColor.cgColor
      oldScrollView.contentView = AppKitSyncClipView(owner: self)
      newScrollView.contentView = AppKitSyncClipView(owner: self)
      oldScrollView.documentView = oldScrollView.diffTextView
      newScrollView.documentView = newScrollView.diffTextView
      setAccessibilityIdentifier("swift-diffs-side-by-side")
    }

    fileprivate func clipViewDidScroll(_ clipView: NSClipView) {
      guard !synchronizing else { return }
      let target =
        clipView === oldScrollView.contentView
        ? newScrollView.contentView : oldScrollView.contentView
      let sourceTextView =
        clipView === oldScrollView.contentView
        ? oldScrollView.diffTextView : newScrollView.diffTextView
      let targetTextView =
        clipView === oldScrollView.contentView
        ? newScrollView.diffTextView : oldScrollView.diffTextView
      let sourceLineHeight = max(sourceTextView.renderedLineHeight, 1)
      let targetLineHeight = max(targetTextView.renderedLineHeight, 1)
      let sourceRowOffset =
        (clipView.bounds.origin.y - sourceTextView.textContainerInset.height) / sourceLineHeight
      let targetY =
        targetTextView.textContainerInset.height + sourceRowOffset * targetLineHeight
      guard target.bounds.origin.y != targetY else { return }

      synchronizing = true
      defer { synchronizing = false }
      target.setBoundsOrigin(NSPoint(x: target.bounds.origin.x, y: targetY))
    }
  }

  @MainActor
  private final class AppKitSyncClipView: NSClipView {
    weak var owner: AppKitSplitContainerView?

    init(owner: AppKitSplitContainerView) {
      self.owner = owner
      super.init(frame: .zero)
    }

    required init?(coder: NSCoder) {
      super.init(coder: coder)
    }

    override func scroll(to point: NSPoint) {
      super.scroll(to: point)
      owner?.clipViewDidScroll(self)
    }

    override func setBoundsOrigin(_ newOrigin: NSPoint) {
      super.setBoundsOrigin(newOrigin)
      owner?.clipViewDidScroll(self)
    }
  }
#endif
