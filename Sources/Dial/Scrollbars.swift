import SwiftUI

// Forms, the profile list and the symbol grid all create their own scroll views.
final class DialHostingView<Content: View>: NSHostingView<Content> {
    override func layout() {
        super.layout()
        configureScrollers(in:self)
    }

    private func configureScrollers(in view:NSView) {
        if let scroll = view as? NSScrollView {
            if scroll.scrollerStyle != .overlay { scroll.scrollerStyle = .overlay }
            for case let bar? in [scroll.verticalScroller,scroll.horizontalScroller] {
                if bar.controlSize != .mini { bar.controlSize = .mini }
            }
            return
        }
        for child in view.subviews { configureScrollers(in:child) }
    }
}
