import AppKit

/// Menüleisten-Icon: „CPU / MEM / HD" mit je einem Mini-Balken. Template-Bild (hell/dunkel automatisch).
/// Bei ausgeschaltetem Ruhezustand steht links eine Tasse davor (wie bei Wachhalte-Apps üblich).
enum StatusIconRenderer {
    static let size = NSSize(width: 38, height: 20)
    /// Breite der Tasse samt Abstand.
    static let awakeWidth: CGFloat = 15

    static func image(cpu: Double, memory: Double, disk: Double, sleepDisabled: Bool = false) -> NSImage {
        let values = [cpu, memory, disk].map { $0.isFinite ? min(1, max(0, $0)) : 0 }
        let cup = sleepDisabled ? awakeSymbol() : nil
        let offset: CGFloat = cup == nil ? 0 : awakeWidth
        let image = NSImage(size: NSSize(width: size.width + offset, height: size.height), flipped: true) { rect in
            if let cup {
                let s = cup.size
                cup.draw(in: NSRect(x: 0, y: (rect.height - s.height) / 2, width: s.width, height: s.height),
                         from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            draw(values: values, in: NSRect(x: offset, y: 0, width: size.width, height: size.height))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = (sleepDisabled ? tr("Ruhezustand aus, ", "Sleep off, ") : "") + tr("CPU \(Format.percent(values[0])), Speicher \(Format.percent(values[1])), Laufwerk \(Format.percent(values[2]))",
                                            "CPU \(Format.percent(values[0])), memory \(Format.percent(values[1])), disk \(Format.percent(values[2]))")
        return image
    }

    private static func awakeSymbol() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
        let symbol = NSImage(systemSymbolName: "cup.and.heat.waves.fill", accessibilityDescription: nil)
            ?? NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)
        return symbol?.withSymbolConfiguration(config)
    }

    private static func draw(values: [Double], in rect: NSRect) {
        let labels = ["CPU", "MEM", "HD"]
        let font = NSFont.systemFont(ofSize: 5.8, weight: .heavy)
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let labelWidth: CGFloat = 16
        let barX = rect.minX + labelWidth + 2
        let barWidth = rect.maxX - barX - 0.5
        let barHeight: CGFloat = 3.4
        let rowHeight = rect.height / 3

        for i in 0..<3 {
            let midY = rowHeight * (CGFloat(i) + 0.5)
            // Großbuchstaben optisch mittig: Grundlinie = Mitte + halbe Versalhöhe.
            let baseline = midY + font.capHeight / 2
            let label = labels[i] as NSString
            let textWidth = label.size(withAttributes: attrs).width
            label.draw(at: NSPoint(x: rect.minX + max(0, (labelWidth - textWidth) / 2), y: baseline - font.ascender),
                       withAttributes: attrs)

            let track = NSRect(x: barX, y: midY - barHeight / 2, width: barWidth, height: barHeight)
            NSColor.black.withAlphaComponent(0.3).setFill()
            NSBezierPath(roundedRect: track, xRadius: barHeight / 2, yRadius: barHeight / 2).fill()

            let v = CGFloat(values[i])
            if v > 0 {
                var fill = track
                fill.size.width = max(barHeight, barWidth * v)
                NSColor.black.setFill()
                NSBezierPath(roundedRect: fill, xRadius: barHeight / 2, yRadius: barHeight / 2).fill()
            }
        }
    }
}
