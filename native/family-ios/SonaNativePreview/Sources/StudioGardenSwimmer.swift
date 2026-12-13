#if DEBUG || SONA_STUDIO
import SwiftUI

/// The silhouette, stripes and eyes identify each friend even without color.
/// Draw the same art on the route card, in the lagoon and inside the net.
struct GardenSwimmer: View {
    let fish: GardenLagoon.Fish

    @ViewBuilder var body: some View {
        if fish == .clownfish {
            GardenArt("game/fish-swimmer-v1")
        } else if fish == .octopus {
            GardenArt("buddy-octopus-rest")
        } else if fish == .whale {
            GardenArt("game/lighthouse-whale-wink").scaleEffect(x: -1, y: 1)
        } else {
            Canvas { context, size in
                context.scaleBy(x: size.width/100, y: size.height/100)
                switch fish {
                case .angelfish: angel(&context)
                case .pufferfish: puffer(&context)
                case .jellyfish: jelly(&context)
                case .seahorse: horse(&context)
                case .turtle: turtle(&context)
                case .shark, .dolphin: finned(&context, dolphin: fish == .dolphin)
                case .clownfish, .whale, .octopus: break
                }
            }
            .aspectRatio(1, contentMode: .fit)
        }
    }

    private var ink: Color { Color(red: 0.10, green: 0.12, blue: 0.29) }

    private func oval(_ rect: CGRect, from top: Color, to bottom: Color, in c: inout GraphicsContext) {
        c.fill(Path(ellipseIn: rect),
               with: .radialGradient(Gradient(colors: [top, bottom]),
                                     center: CGPoint(x: rect.midX - rect.width * 0.14, y: rect.minY + rect.height * 0.23),
                                     startRadius: 0, endRadius: rect.height * 0.85))
    }

    private func eye(_ c: inout GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat = 1) {
        func spot(_ dx: CGFloat, _ dy: CGFloat, _ r: CGFloat, _ color: Color) {
            let rect = CGRect(x: x + scale * (dx-r), y: y + scale * (dy-r),
                              width: r*scale*2, height: r*scale*2)
            c.fill(Path(ellipseIn: rect), with: .color(color))
        }
        spot(0, 0, 11, .white)
        spot(1, 0.8, 8.6, ink)
        spot(3.5, -1.8, 3, .white)
    }

    private func smile(_ c: inout GraphicsContext, x: CGFloat, y: CGFloat) {
        var lips = Path()
        lips.move(to: CGPoint(x: x - 5, y: y))
        lips.addQuadCurve(to: CGPoint(x: x + 5, y: y), control: CGPoint(x: x, y: y + 7))
        c.stroke(lips, with: .color(ink), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    private func angel(_ c: inout GraphicsContext) {
        let lavender = Color(red: 0.74, green: 0.64, blue: 1)
        let deep = Color(red: 0.21, green: 0.18, blue: 0.65)
        let gold = Color(red: 1, green: 0.75, blue: 0.11)
        var fins = Path()
        fins.move(to: CGPoint(x: 3, y: 27))
        fins.addQuadCurve(to: CGPoint(x: 42, y: 50), control: CGPoint(x: 24, y: 29))
        fins.addQuadCurve(to: CGPoint(x: 3, y: 75), control: CGPoint(x: 24, y: 71))
        fins.addQuadCurve(to: CGPoint(x: 3, y: 27), control: CGPoint(x: 18, y: 51))
        fins.move(to: CGPoint(x: 23, y: 6))
        fins.addQuadCurve(to: CGPoint(x: 79, y: 50), control: CGPoint(x: 61, y: 6))
        fins.addQuadCurve(to: CGPoint(x: 23, y: 94), control: CGPoint(x: 61, y: 94))
        fins.addQuadCurve(to: CGPoint(x: 23, y: 6), control: CGPoint(x: 42, y: 50))
        c.fill(fins, with: .linearGradient(Gradient(colors: [gold, .orange, gold]),
                                         startPoint: .zero, endPoint: CGPoint(x: 0, y: 100)))
        let body = CGRect(x: 20, y: 17, width: 78, height: 67)
        oval(body, from: lavender, to: deep, in: &c)
        var clipped = c
        clipped.clip(to: Path(ellipseIn: body))
        for x: CGFloat in [31, 52] {
            var stripe = Path()
            stripe.move(to: CGPoint(x: x, y: 15))
            stripe.addQuadCurve(to: CGPoint(x: x, y: 86), control: CGPoint(x: x - 14, y: 50))
            clipped.stroke(stripe, with: .color(SonaPalette.yellow), lineWidth: 9)
        }
        eye(&c, x: 74, y: 43)
        smile(&c, x: 85, y: 59)
    }

    private func puffer(_ c: inout GraphicsContext) {
        let moss = Color(red: 0.04, green: 0.53, blue: 0.34)
        let lime = Color(red: 0.81, green: 1, blue: 0.40)
        oval(CGRect(x: 3, y: 30, width: 25, height: 26), from: lime, to: moss, in: &c)
        oval(CGRect(x: 3, y: 48, width: 25, height: 26), from: lime, to: moss, in: &c)
        for i in 0..<14 {
            let angle = Double(i) * .pi/7
            var thorn = Path()
            thorn.move(to: CGPoint(x: 54 + 32*cos(angle-0.22), y: 50 + 34*sin(angle-0.22)))
            thorn.addQuadCurve(to: CGPoint(x: 54 + 32*cos(angle+0.22), y: 50 + 34*sin(angle+0.22)),
                               control: CGPoint(x: 54 + 54*cos(angle), y: 50 + 60*sin(angle)))
            c.fill(thorn, with: .color(moss))
        }
        oval(CGRect(x: 18, y: 12, width: 74, height: 76), from: lime, to: moss, in: &c)
        oval(CGRect(x: 36, y: 55, width: 52, height: 30), from: .white, to: SonaPalette.yellow, in: &c)
        for (x,y) in [(33,39), (45,28), (48,47), (30,57)] {
            c.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 7, height: 7)), with: .color(moss.opacity(0.7)))
        }
        eye(&c, x: 72, y: 43)
        smile(&c, x: 78, y: 59)
    }

    private func jelly(_ c: inout GraphicsContext) {
        let pink = Color(red: 0.98, green: 0.34, blue: 0.54)
        for i in 0..<4 {
            let x = CGFloat(24 + i * 17)
            let end: CGFloat = i.isMultiple(of: 2) ? 79 : 89
            var tentacle = Path()
            tentacle.move(to: CGPoint(x: x, y: 48))
            tentacle.addCurve(to: CGPoint(x: x + 2, y: end),
                              control1: CGPoint(x: x - 15, y: 65), control2: CGPoint(x: x + 11, y: end - 14))
            c.stroke(tentacle, with: .color(i.isMultiple(of: 2) ? .purple : pink),
                     style: StrokeStyle(lineWidth: 9, lineCap: .round))
        }
        var dome = Path()
        dome.move(to: CGPoint(x: 9, y: 49))
        dome.addCurve(to: CGPoint(x: 91, y: 49), control1: CGPoint(x: 10, y: -7), control2: CGPoint(x: 90, y: -7))
        dome.addCurve(to: CGPoint(x: 9, y: 49), control1: CGPoint(x: 90, y: 71), control2: CGPoint(x: 10, y: 71))
        c.fill(dome, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.84, blue: 0.95), pink, .purple]),
                                           center: CGPoint(x: 37, y: 19), startRadius: 1, endRadius: 61))
        eye(&c, x: 34, y: 37, scale: 0.84)
        eye(&c, x: 65, y: 37, scale: 0.84)
        smile(&c, x: 50, y: 47)
    }

    private func turtle(_ c: inout GraphicsContext) {
        let mint = Color(red: 0.67, green: 0.98, blue: 0.41)
        let sea = Color(red: 0.10, green: 0.64, blue: 0.42)
        let green = Color(red: 0.02, green: 0.38, blue: 0.27)
        var fin = Path()
        fin.move(to: CGPoint(x: 17, y: 48))
        fin.addQuadCurve(to: CGPoint(x: 2, y: 77), control: CGPoint(x: 5, y: 53))
        fin.addQuadCurve(to: CGPoint(x: 34, y: 58), control: CGPoint(x: 21, y: 79))
        fin.move(to: CGPoint(x: 45, y: 58))
        fin.addQuadCurve(to: CGPoint(x: 66, y: 87), control: CGPoint(x: 46, y: 76))
        fin.addQuadCurve(to: CGPoint(x: 60, y: 57), control: CGPoint(x: 77, y: 68))
        c.fill(fin, with: .color(sea))
        oval(CGRect(x: 7, y: 22, width: 67, height: 47), from: mint, to: green, in: &c)
        for (x, y) in [(14,39), (30,27), (47,36)] {
            oval(CGRect(x: x, y: y, width: 18, height: 15), from: sea, to: green, in: &c)
        }
        oval(CGRect(x: 10, y: 53, width: 61, height: 11), from: SonaPalette.yellow, to: .orange, in: &c)
        oval(CGRect(x: 58, y: 27, width: 40, height: 38), from: mint, to: sea, in: &c)
        eye(&c, x: 81, y: 40, scale: 0.83)
        smile(&c, x: 85, y: 54)
    }

    private func finned(_ c: inout GraphicsContext, dolphin: Bool) {
        let top = dolphin ? Color(red: 0.38, green: 0.91, blue: 0.98) : Color(red: 0.60, green: 0.74, blue: 0.98)
        let deep = dolphin ? Color(red: 0.08, green: 0.41, blue: 0.74) : Color(red: 0.20, green: 0.26, blue: 0.52)
        var fin = Path()
        fin.move(to: CGPoint(x: 10, y: 49))
        fin.addQuadCurve(to: CGPoint(x: 2, y: 27), control: CGPoint(x: 10, y: 36))
        fin.addQuadCurve(to: CGPoint(x: 31, y: 50), control: CGPoint(x: 21, y: 27))
        fin.addQuadCurve(to: CGPoint(x: 1, y: 72), control: CGPoint(x: 24, y: 67))
        fin.addQuadCurve(to: CGPoint(x: 10, y: 49), control: CGPoint(x: 12, y: 58))
        fin.move(to: CGPoint(x: 30, y: 39))
        fin.addQuadCurve(to: CGPoint(x: 32, y: 10), control: CGPoint(x: dolphin ? 46 : 32, y: 21))
        fin.addQuadCurve(to: CGPoint(x: 59, y: 32), control: CGPoint(x: 50, y: 12))
        c.fill(fin, with: .color(deep))
        var body = Path()
        body.move(to: CGPoint(x: 16, y: 49))
        body.addCurve(to: CGPoint(x: 93, y: 48), control1: CGPoint(x: 34, y: 20), control2: CGPoint(x: 77, y: 14))
        body.addCurve(to: CGPoint(x: 16, y: 49), control1: CGPoint(x: 91, y: 86), control2: CGPoint(x: 40, y: 78))
        c.fill(body, with: .radialGradient(Gradient(colors: [top, deep]),
                                           center: CGPoint(x: 60, y: 27), startRadius: 0, endRadius: 46))
        var belly = c
        belly.clip(to: body)
        oval(CGRect(x: 28, y: 54, width: 72, height: 32), from: .white, to: top, in: &belly)
        if dolphin { oval(CGRect(x: 77, y: 46, width: 22, height: 11), from: top, to: deep, in: &c) }
        var flipper = Path()
        flipper.move(to: CGPoint(x: 47, y: 52))
        flipper.addQuadCurve(to: CGPoint(x: 29, y: 81), control: CGPoint(x: 29, y: 66))
        flipper.addQuadCurve(to: CGPoint(x: 60, y: 56), control: CGPoint(x: 54, y: 76))
        c.fill(flipper, with: .color(deep))
        eye(&c, x: 71, y: 42)
        smile(&c, x: 79, y: 57)
    }

    private func horse(_ c: inout GraphicsContext) {
        let coral = Color(red: 0.97, green: 0.30, blue: 0.14)
        let gold = Color(red: 1, green: 0.84, blue: 0.11)
        var tail = Path()
        tail.move(to: CGPoint(x: 45, y: 34))
        tail.addCurve(to: CGPoint(x: 43, y: 86), control1: CGPoint(x: 35, y: 61), control2: CGPoint(x: 80, y: 80))
        tail.addCurve(to: CGPoint(x: 35, y: 78), control1: CGPoint(x: 19, y: 92), control2: CGPoint(x: 21, y: 65))
        c.stroke(tail, with: .color(coral), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        for (x,y) in [(43,4),(27,11),(22,25),(19,49)] {
            oval(CGRect(x: x, y: y, width: 21, height: 16), from: .pink, to: .red, in: &c)
        }
        oval(CGRect(x: 33, y: 39, width: 31, height: 38), from: SonaPalette.yellow, to: coral, in: &c)
        oval(CGRect(x: 54, y: 31, width: 33, height: 14), from: gold, to: coral, in: &c)
        oval(CGRect(x: 80, y: 28, width: 12, height: 20), from: gold, to: coral, in: &c)
        oval(CGRect(x: 28, y: 9, width: 46, height: 42), from: gold, to: coral, in: &c)
        eye(&c, x: 57, y: 27)
    }
}
#endif
