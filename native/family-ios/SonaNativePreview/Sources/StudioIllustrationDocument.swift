#if DEBUG || SONA_STUDIO
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Local, letter-size PDF. Only the validated story and its illustrations go
/// onto the page. The renderer has no dependency on a profile, message, family
/// code, private reference image or account. Page numbers are physical pages.
struct StudioIllustrationDocument {
    enum Format: String, Identifiable {
        case story = "Storybook"
        case games = "Paper games"
        case coloring = "Coloring pages"
        var id: String { rawValue }
    }

    typealias Art = StudioIllustrationAssets
    typealias Scene = StudioIllustrationFrame
    static let paper = CGRect(x: 0, y: 0, width: 612, height: 792)
    private let activity: StudioActivity
    private let format: Format
    private let coloringPages: [String]
    private let c: CGContext
    private var ink: UInt32 { format == .coloring ? 0x161616 : 0x243651 }
    private var teal: UInt32 { format == .coloring ? 0x161616 : 0x126D72 }
    private var rule: UInt32 { format == .coloring ? 0x353535 : 0xACCFCC }

    static func make(_ activity: StudioActivity, format: Format) -> Data? {
        guard !Task.isCancelled, activity.isValid, format != .story || activity.kind == "book" else { return nil }
        let coloringPages = format == .coloring ? album(activity) : []
        if format == .coloring {
            guard coloringPages.count == activity.steps.count,
                  coloringPages.allSatisfy({ !StudioArt.regions($0).isEmpty }) else { return nil }
        } else {
            guard activity.steps.allSatisfy({ Art.word($0.word) != nil }) else { return nil }
        }
        let data = NSMutableData()
        var mediaBox = paper
        let info: [CFString: Any] = [kCGPDFContextTitle: "Sona \(format.rawValue)",
                                     kCGPDFContextCreator: "Sona"]
        guard let output = CGDataConsumer(data: data as CFMutableData),
              let pdf = CGContext(consumer: output, mediaBox: &mediaBox, info as CFDictionary) else { return nil }
        let book = Self(activity: activity, format: format, coloringPages: coloringPages, c: pdf)
        let count: Int
        switch format {
        case .story: count = activity.steps.count + (activity.fork?.alternate.count ?? 0)
        case .coloring: count = activity.steps.count
        case .games: count = 3
        }
        for index in 0..<count {
            if Task.isCancelled { pdf.closePDF(); return nil }
            let complete = autoreleasepool {
                pdf.beginPDFPage(nil)
                defer { pdf.endPDFPage() }
                pdf.addDestination("page-\(index+1)" as CFString, at: CGPoint(x: 0, y: paper.height))
                pdf.translateBy(x: 0, y: Self.paper.height)
                pdf.scaleBy(x: 1, y: -1)
                pdf.interpolationQuality = .high
                CGPDFContextBeginTag(pdf, .section, [CGPDFTagProperty.languageText.rawValue: "en-US"] as CFDictionary)
                defer { CGPDFContextEndTag(pdf) }
                book.header(index + 1, count: count)
                defer { book.footer(index + 1) }
                switch format {
                case .story: return book.story(index)
                case .coloring: book.coloring(index)
                case .games: book.game(index)
                }
                return true
            }
            if !complete { pdf.closePDF(); return nil }
        }
        // The consumer writes the cross-reference table when closePDF runs.
        pdf.closePDF()
        return data as Data
    }

    private func header(_ page: Int, count: Int) {
        text("Sona", 23, CGRect(x: 40, y: 27, width: 82, height: 32), weight: .bold, tint: teal)
        text(format.rawValue, 13, CGRect(x: 120, y: 30, width: 250, height: 30), weight: .medium)
        text("\(page) of \(count)", 14, CGRect(x: 480, y: 30, width: 92, height: 30), weight: .bold,
             tint: teal, align: .right)
        ruleLine(40, 65, 572, 65)
    }

    private func footer(_ page: Int) {
        ruleLine(40, 726, 572, 726)
        let label: String
        if format == .story {
            if let fork = activity.fork, page > 2 {
                label = page > activity.steps.count ? fork.right : fork.left
            } else {
                label = "Read together"
            }
        } else {
            label = activity.title
        }
        text(label, 12, CGRect(x: 40, y: 731, width: 438, height: 33), weight: .medium)
        text("Page \(page)", 12, CGRect(x: 489, y: 731, width: 83, height: 33), weight: .bold, align: .right)
    }

    private func story(_ page: Int) -> Bool {
        let alternate = page >= activity.steps.count
        let index = alternate ? page - activity.steps.count + 2 : page
        let branch = activity.reading(alternate: alternate)
        let step = branch.steps[index]
        text(activity.title, 28, CGRect(x: 40, y: 73, width: 532, height: 61), weight: .bold, role: .header1)
        let picture = CGRect(x: 40, y: 143, width: 532, height: 319.2)
        guard let frame = Scene(activity: branch, index: index),
              let raw = frame.image() else { return false }
        c.saveGState()
        c.addPath(round(picture, 22))
        c.clip()
        figure(frame.description) { Scene.draw(c, Self.printImage(raw), picture) }
        c.restoreGState()
        text(step.text, 23, CGRect(x: 42, y: 469, width: 528, height: 127), weight: .medium)
        let ending = index == branch.steps.count - 1
        let choice = index == 1 ? activity.fork : nil
        let width: CGFloat = choice == nil ? 532 : 218
        panel(CGRect(x: 40, y: 607, width: width, height: 99), fill: 0xEAF7F4)
        let art = CGRect(x: 56, y: 621, width: 70, height: 70)
        Scene.stamp(c, Art.word(step.word), art)
        text("Story word", 13, CGRect(x: 140, y: 623, width: 110, height: 23), weight: .bold, tint: teal)
        text(step.word, 28, CGRect(x: 140, y: 644, width: choice == nil ? 190 : 108, height: 41), weight: .bold)
        if let choice {
            text("Choose a path", 16, CGRect(x: 278, y: 605, width: 292, height: 26), weight: .bold)
            for (i, option) in [choice.left, choice.right].enumerated() {
                let y = CGFloat(631 + i*37)
                let next = i == 0 ? 3 : activity.steps.count+1
                link(CGRect(x: 278, y: y, width: 294, height: 36), to: next) {
                    text(option, 15, CGRect(x: 278, y: y, width: 219, height: 36), weight: .medium)
                    text("Page \(next)", 14,
                         CGRect(x: 496, y: y, width: 76, height: 36), weight: .bold, tint: teal, align: .right)
                }
            }
        } else if ending {
            text("The end", 19, CGRect(x: 345, y: 619, width: 203, height: 34), weight: .bold,
                 tint: teal, align: .right)
            if activity.fork != nil {
                let returnBox = CGRect(x: 345, y: 648, width: 203, height: 45)
                link(returnBox, to: 2) {
                    text("Try the other path on page 2.", 14, returnBox, weight: .medium, align: .right)
                }
            }
        } else {
            let next = CGRect(x: 348, y: 620, width: 198, height: 72)
            link(next, to: page+2) {
                text("Turn to page \(page + 2)", 15, next, weight: .bold, tint: teal, align: .right)
            }
        }
        return true
    }

    // DCT-compressed image data keeps a two-ending, ten-page book portable.
    // Type and outlines stay vector-sharp, even when the scene is compressed.
    private static func printImage(_ input: CGImage) -> CGImage {
        let buffer = NSMutableData()
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.90]
        guard let dest = CGImageDestinationCreateWithData(buffer as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else { return input }
        CGImageDestinationAddImage(dest, input, options as CFDictionary)
        guard CGImageDestinationFinalize(dest),
              let provider = CGDataProvider(data: buffer as CFData),
              let output = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true,
                                   intent: .defaultIntent) else { return input }
        return output
    }

    // Keep the in-app album's exact order. For story and game companions,
    // give a recurring subject different friends instead of duplicate sheets.
    static func album(_ activity: StudioActivity) -> [String] {
        if activity.play == "color" { return activity.steps.indices.map(activity.picture(at:)) }
        let themes = activity.interests.compactMap { StudioDesign.pictures[$0] }
        let scenes = activity.steps.indices.compactMap { Scene(activity: activity, index: $0)?.scene.motif }
        var used = Set<String>()
        return activity.steps.indices.compactMap { index in
            let first = scenes.indices.contains(index) ? [scenes[index]] : []
            return (first + themes + scenes + StudioScene.motifs).first { used.insert($0).inserted }
        }
    }

    private func coloring(_ index: Int) {
        let step = activity.steps[index]
        let motif = coloringPages[index]
        let name = ["dino": "dinosaur", "sub": "submarine", "soccer": "soccer ball"][motif] ?? motif
        text("Color the \(name)", 29, CGRect(x: 40, y: 80, width: 532, height: 50), weight: .bold, role: .header1)
        figure("A large outline of the \(name) to color.") {
            Scene.picture(c, motif, in: CGRect(x: 41, y: 134, width: 530, height: 397.5), colors: nil)
        }
        let caption = CGRect(x: 40, y: 555, width: 219, height: 150)
        panel(caption, stroke: rule, dashed: true)
        text("Color the word", 15, CGRect(x: 50, y: 567, width: 199, height: 35), weight: .medium, align: .center)
        text(step.word, 49, CGRect(x: 50, y: 606, width: 199, height: 68), weight: .bold, align: .center, outline: true)
        panel(CGRect(x: 274, y: 555, width: 298, height: 150), stroke: rule)
        text("Draw your own picture here", 13, CGRect(x: 287, y: 565, width: 272, height: 26),
             weight: .medium, align: .center)
    }

    private func game(_ page: Int) {
        let titles = ["Picture trail", "Finish the pattern", "Memory cards"]
        let prompts = [
            "Start with your friend. Follow the dots with a finger and stop at each picture. Can you find them all on the cards on page 3?",
            "Look at the pictures in each row. Draw or write what comes next in the empty space.",
            "Grown-ups can cut along the dashed lines. Turn the cards face down. Flip two at a time and keep each pair you find."
        ]
        text(titles[page], 28, CGRect(x: 40, y: 74, width: 532, height: 43), weight: .bold, role: .header1)
        text(prompts[page], 16, CGRect(x: 40, y: 120, width: 532, height: 60), weight: .medium)
        let steps = activity.steps
        if page == 0 {
            trail()
        } else if page == 1 {
            let h = CGFloat(516) / CGFloat(steps.count)
            for i in steps.indices {
                let y = 190 + CGFloat(i) * h
                let order = i.isMultiple(of: 2) ? [0, 1, 0, 1, 0] : [0, 0, 1, 0, 0]
                let words = order.map { steps[(i+$0)%steps.count].word }.joined(separator: ", ")
                CGPDFContextBeginTag(c, .figure, [CGPDFTagProperty.alternativeText.rawValue: "Row \(i+1). \(words). What comes next?"] as CFDictionary)
                defer { CGPDFContextEndTag(c) }
                panel(CGRect(x: 40, y: y, width: 532, height: h-10), fill: i.isMultiple(of: 2) ? 0xECF8F6 : 0xFFFAEC)
                for (col, offset) in order.enumerated() {
                    let step = steps[(i+offset)%steps.count]
                    let x = CGFloat(51+col*86)
                    let side = min(69, h-25)
                    Scene.stamp(c, Art.word(step.word), CGRect(x: x, y: y+(h-side-10)/2, width: side, height: side))
                }
                panel(CGRect(x: 477, y: y+7, width: 85, height: h-24), fill: 0xFFFFFF, stroke: teal, dashed: true)
            }
        } else {
            let columns = steps.count / 2
            let w = CGFloat(528) / CGFloat(columns), h: CGFloat = 129
            for n in 0..<(steps.count*2) {
                let slot = n < steps.count ? n : (steps.count*2-n) % steps.count
                let x = 42 + CGFloat(n % columns) * w
                let y = 190 + CGFloat(n / columns) * h
                Scene.stamp(c, Art.word(steps[slot].word), CGRect(x: x+w/2-38, y: y+9, width: 76, height: 76))
                text(steps[slot].word, 21, CGRect(x: x+5, y: y+84, width: w-10, height: 38), weight: .bold, align: .center)
            }
            for n in 0...columns {
                let x = 42 + CGFloat(n)*w
                ruleLine(x, 190, x, 706, dashed: true)
            }
            for n in 0...4 {
                let y = 190 + CGFloat(n)*h
                ruleLine(42, y, 570, y, dashed: true)
            }
        }
    }

    private func trail() {
        let steps = activity.steps
        let route = steps.count == 4 ? [0, 2, 3, 5] : [0, 1, 2, 3, 4, 5]
        let rows: [CGPoint] = [(143,299),(307,260),(479,303),(464,515),(286,447),(124,560)].map { CGPoint(x: $0, y: $1) }
        let start = CGPoint(x: 56, y: 198), finish = CGPoint(x: 481, y: 640)
        let routePoints = [start] + route.map { rows[$0] } + [finish]
        c.saveGState()
        c.setLineCap(.round)
        c.setLineWidth(5)
        c.setLineDash(phase: 0, lengths: [1, 13])
        c.setStrokeColor(Scene.ink(teal))
        c.move(to: start)
        for i in 1..<routePoints.count {
            let previous = routePoints[i-1], point = routePoints[i]
            let bend = i == routePoints.count-1 ? CGFloat(713) : (previous.y + point.y) * 0.5 - 23
            c.addQuadCurve(to: point, control: CGPoint(x: (point.x + previous.x) * 0.5, y: bend))
        }
        c.strokePath()
        c.restoreGState()
        Scene.stamp(c, Art.buddy(activity.buddy, pose: "cheer"), CGRect(x: 36, y: 177, width: 68, height: 68))
        for (i, slot) in route.enumerated() {
            let point = rows[slot]
            let box = CGRect(x: point.x-67, y: point.y-65, width: 134, height: 132)
            panel(box, fill: i.isMultiple(of: 2) ? 0xECF8F6 : 0xFFFAEC, stroke: rule)
            Scene.stamp(c, Art.word(steps[i].word), CGRect(x: point.x-42, y: point.y-58, width: 84, height: 84))
            text(steps[i].word, 19, CGRect(x: box.minX+3, y: point.y+26, width: box.width-6, height: 36),
                 weight: .bold, align: .center)
        }
        Scene.stamp(c, Art.accent(.chest), CGRect(x: 413, y: 585, width: 139, height: 115))
    }

    private func figure(_ description: String, draw: () -> Void) {
        CGPDFContextBeginTag(c, .figure, [CGPDFTagProperty.alternativeText.rawValue: description] as CFDictionary)
        draw()
        CGPDFContextEndTag(c)
    }

    // Local named jump targets work offline and the same page numbers work
    // on paper. PDF annotations use the PDF page's bottom-left origin.
    private func link(_ box: CGRect, to page: Int, draw: () -> Void) {
        CGPDFContextBeginTag(c, .link, [CGPDFTagProperty.titleText.rawValue: "Page \(page)"] as CFDictionary)
        draw()
        let area = CGRect(x: box.minX, y: Self.paper.height-box.maxY, width: box.width, height: box.height)
        c.setDestination("page-\(page)" as CFString, for: area)
        CGPDFContextEndTag(c)
    }

    private enum Weight: String {
        case medium = "AvenirNext-Medium"
        case bold = "AvenirNext-Bold"
    }

    /// Fit measured CoreText runs rather than counting characters. Long titles,
    /// a final line of dialogue and curly quotation marks all survive printing.
    private func text(_ value: String, _ size: CGFloat, _ box: CGRect, weight: Weight, tint: UInt32? = nil,
                      align: CTTextAlignment = .left, outline: Bool = false, role: CGPDFTagType = .paragraph) {
        var alignment = align
        let paragraph = withUnsafePointer(to: &alignment) { p in
            var setting = CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: p)
            return CTParagraphStyleCreate(&setting, 1)
        }
        var pointSize = size
        while pointSize >= 8 {
            let font = CTFontCreateWithName(weight.rawValue as CFString, pointSize, nil)
            var style: [NSAttributedString.Key: Any] = [
                .init(kCTFontAttributeName as String): font,
                .init(kCTForegroundColorAttributeName as String): Scene.ink(tint ?? ink),
                .init(kCTParagraphStyleAttributeName as String): paragraph
            ]
            if outline { style[.init(kCTStrokeWidthAttributeName as String)] = 2.2 }
            let run = NSAttributedString(string: value, attributes: style)
            let setter = CTFramesetterCreateWithAttributedString(run as CFAttributedString)
            let required = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(),
                nil, CGSize(width: box.width, height: 4096), nil)
            if required.height <= box.height {
                let height = min(box.height, ceil(required.height) + 1)
                let path = CGPath(rect: CGRect(x: 0, y: 0, width: box.width, height: height), transform: nil)
                let frame = CTFramesetterCreateFrame(setter, CFRange(), path, nil)
                if CTFrameGetVisibleStringRange(frame).length == run.length {
                    c.saveGState()
                    c.textMatrix = .identity
                    c.translateBy(x: box.minX, y: box.midY + height/2)
                    c.scaleBy(x: 1, y: -1)
                    CGPDFContextBeginTag(c, role, [CGPDFTagProperty.actualText.rawValue: value] as CFDictionary)
                    CTFrameDraw(frame, c)
                    CGPDFContextEndTag(c)
                    c.restoreGState()
                    return
                }
            }
            pointSize -= 0.5
        }
    }

    private func round(_ rect: CGRect, _ radius: CGFloat = 15) -> CGPath {
        CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func panel(_ rect: CGRect, fill: UInt32? = nil, stroke: UInt32? = nil, dashed: Bool = false) {
        c.saveGState()
        if let fill {
            c.setFillColor(Scene.ink(fill))
            c.addPath(round(rect))
            c.fillPath()
        }
        if let stroke {
            if dashed { c.setLineDash(phase: 0, lengths: [4, 4]) }
            c.setStrokeColor(Scene.ink(stroke))
            c.addPath(round(rect))
            c.strokePath()
        }
        c.restoreGState()
    }

    private func ruleLine(_ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat, dashed: Bool = false) {
        c.saveGState()
        if dashed { c.setLineDash(phase: 0, lengths: [4, 4]) }
        c.setStrokeColor(Scene.ink(dashed ? ink : rule))
        c.move(to: CGPoint(x: x, y: y))
        c.addLine(to: CGPoint(x: x2, y: y2))
        c.strokePath()
        c.restoreGState()
    }
}
#endif
