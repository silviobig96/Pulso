import AppKit

/// Keep long combinations on two compact lines on Macs with a camera housing.
@MainActor
func renderBar(_ b: NSStatusBarButton, _ p: PulseSample, _ pins: Pins,_ indicator: String = "") {
    let title = indicator + pins.title(p)
    let normal = NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium)
    let width = (title as NSString).size(withAttributes:[.font:normal]).width
    b.setAccessibilityLabel("Pulso · " + title)
    if width < 257 || pins.items.count < 3 {
        b.image = nil
        b.imagePosition = .noImage
        b.title = title
        return
    }
    var texts = pins.items.map { $0.status(p) }
    texts[0] = indicator + texts[0]
    let font = NSFont.monospacedDigitSystemFont(ofSize:9,weight:.medium)
    let attrs: [NSAttributedString.Key:Any] = [.font:font,.foregroundColor:NSColor.black]
    func measure(_ line: String) -> CGFloat { (line as NSString).size(withAttributes:attrs).width }
    var lines = ["",""]
    var best = CGFloat.greatestFiniteMagnitude
    for split in 1..<texts.count {
        let a = texts[..<split].joined(separator:"   ")
        let c = texts[split...].joined(separator:"   ")
        let w = max(measure(a),measure(c))
        if w < best { best = w; lines = [a,c] }
    }
    let size = NSSize(width:ceil(best)+2,height:21)
    let image = NSImage(size:size)
    image.lockFocus()
    for i in lines.indices {
        let x = round((size.width-measure(lines[i]))/2)
        let y: CGFloat = i == 0 ? 10 : 0
        (lines[i] as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:attrs)
    }
    image.unlockFocus()
    image.isTemplate = true
    b.title = ""
    b.imagePosition = .imageOnly
    b.image = image
}
