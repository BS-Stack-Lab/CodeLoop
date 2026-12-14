import SwiftUI
import AppKit

// Draw numbers only for lines in the viewport. The text view scrolls in both axes.
private final class Gutter: NSView {
    weak var editor: NSTextView?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        guard let text = editor, let layout = text.layoutManager,
              let container = text.textContainer else { return }
        let origin = text.textContainerOrigin
        let visible = text.visibleRect.offsetBy(dx: -origin.x, dy: -origin.y)
        let range = layout.glyphRange(forBoundingRect: visible, in: container)
        let first = layout.characterRange(forGlyphRange: range, actualGlyphRange: nil).location
        let ns = text.string as NSString
        var line = 1
        if first > 0 {
            line += ns.substring(to: first).utf8.filter { $0 == 10 }.count
        }
        let attr: [NSAttributedString.Key: Any] = [
            .font: text.font ?? NSFont.monospacedSystemFont(ofSize: 14, weight: .regular),
            .foregroundColor: NSColor(calibratedRed: 0.48, green: 0.55, blue: 0.66, alpha: 1)
        ]
        func number(_ rect: CGRect) {
            let s = String(line) as NSString
            s.draw(at: NSPoint(x: bounds.width - s.size(withAttributes: attr).width - 10,
                               y: rect.minY - visible.minY), withAttributes: attr)
            line += 1
        }
        layout.enumerateLineFragments(forGlyphRange: range) { rect, _, _, _, _ in number(rect) }
        if ns.length == 0 || text.string.hasSuffix("\n") {
            number(layout.extraLineFragmentRect)
        }
    }
}

private final class SourceText: NSTextView {
    override func insertTab(_ sender: Any?) {
        insertText("    ", replacementRange: selectedRange())
    }
}

struct SourceEditor: NSViewRepresentable {
    let text: String
    let editable: Bool
    let changed: (String) -> Void

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SourceEditor
        fileprivate let gutter = Gutter()
        fileprivate weak var editor: NSTextView?
        init(_ parent: SourceEditor) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            if let editor { parent.changed(editor.string) }
            refresh()
        }
        @objc func refresh() { gutter.needsDisplay = true }
        deinit { NotificationCenter.default.removeObserver(self) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSView {
        let host = NSView()
        let scroll = NSScrollView()
        let gutter = context.coordinator.gutter
        for view in [gutter, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(view)
            view.topAnchor.constraint(equalTo: host.topAnchor).isActive = true
            view.bottomAnchor.constraint(equalTo: host.bottomAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            gutter.widthAnchor.constraint(equalToConstant: 52),
            scroll.leadingAnchor.constraint(equalTo: gutter.trailingAnchor),
            scroll.trailingAnchor.constraint(equalTo: host.trailingAnchor)
        ])
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        let view = SourceText(frame: .zero)
        view.isRichText = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.allowsUndo = true
        view.font = .monospacedSystemFont(ofSize: 15, weight: .regular)
        view.textColor = NSColor(calibratedWhite: 0.93, alpha: 1)
        view.insertionPointColor = .white
        view.drawsBackground = false
        view.textContainerInset = NSSize(width: 3, height: 16)
        view.isHorizontallyResizable = true
        view.isVerticallyResizable = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width, .height]
        view.textContainer?.widthTracksTextView = false
        view.textContainer?.containerSize = view.maxSize
        view.setAccessibilityLabel("풀이 코드")
        view.string = text
        view.delegate = context.coordinator
        scroll.documentView = view
        gutter.editor = view
        context.coordinator.editor = view
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.refresh),
                                               name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        return host
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.parent = self
        guard let editor = context.coordinator.editor else { return }
        editor.isEditable = editable
        if editor.string != text && !editor.hasMarkedText() { editor.string = text }
        context.coordinator.refresh()
    }
}
