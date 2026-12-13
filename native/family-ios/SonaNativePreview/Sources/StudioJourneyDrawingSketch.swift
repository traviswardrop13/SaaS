#if (DEBUG && !SONA_STUDIO_SALES) || (SONA_STUDIO && SONA_STUDIO_SALES && SONA_STUDIO_JOURNEYS)
import SwiftUI

enum JourneyPaintTool:String,CaseIterable {
    case pen="Draw", fill="Fill", erase="Erase"
    var icon:String {
        switch self {
        case .pen:return "pencil"
        case .fill:return "drop.fill"
        case .erase:
            if #available(iOS 16.0,*) {return "eraser.fill"}
            return "pencil.slash"
        }
    }
}

enum JourneyArtGuide:String,CaseIterable {
    case none="No guide",cat="Kitten",bot="Robot",star="Star"
    var path:CGPath {
        let p=CGMutablePath()
        func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){
            p.addEllipse(in:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
        }
        func line(_ x:CGFloat,_ y:CGFloat){p.addLine(to:CGPoint(x:x,y:y))}
        switch self {
        case .none:break
        case .cat:
            p.move(to:CGPoint(x:84,y:233))
            line(92,74);line(194,153)
            p.addQuadCurve(to:CGPoint(x:318,y:153),control:CGPoint(x:256,y:133))
            line(420,74);line(428,233)
            p.addCurve(to:CGPoint(x:84,y:233),control1:CGPoint(x:501,y:484),control2:CGPoint(x:11,y:484))
            p.closeSubpath()
            p.move(to:CGPoint(x:212,y:311))
            p.addQuadCurve(to:CGPoint(x:256,y:305),control:CGPoint(x:228,y:343))
            p.addQuadCurve(to:CGPoint(x:300,y:311),control:CGPoint(x:284,y:343))
            p.move(to:CGPoint(x:232,y:273));line(280,273);line(256,305);p.closeSubpath()
            for x in [175,337] {dot(CGFloat(x),242,23)}
            p.move(to:CGPoint(x:46,y:284));line(132,296)
            p.move(to:CGPoint(x:51,y:332));line(132,322)
            p.move(to:CGPoint(x:466,y:284));line(380,296)
            p.move(to:CGPoint(x:461,y:332));line(380,322)
        case .bot:
            p.addRoundedRect(in:CGRect(x:82,y:147,width:348,height:273),cornerWidth:56,cornerHeight:56)
            p.addRoundedRect(in:CGRect(x:132,y:193,width:248,height:116),cornerWidth:44,cornerHeight:44)
            p.addRoundedRect(in:CGRect(x:163,y:345,width:186,height:37),cornerWidth:12,cornerHeight:12)
            p.move(to:CGPoint(x:82,y:218))
            p.addCurve(to:CGPoint(x:82,y:338),control1:CGPoint(x:10,y:218),control2:CGPoint(x:10,y:338))
            p.move(to:CGPoint(x:430,y:218))
            p.addCurve(to:CGPoint(x:430,y:338),control1:CGPoint(x:502,y:218),control2:CGPoint(x:502,y:338))
            p.move(to:CGPoint(x:256,y:147));line(256,108)
            dot(256,81,27);dot(198,250,22);dot(314,250,22)
        case .star:
            for i in 0..<10 {
                let a=CGFloat(i)*CGFloat.pi/5-CGFloat.pi/2
                let r:CGFloat=i%2 == 0 ? 218:137
                let x=256+cos(a)*r,y=265+sin(a)*r
                if i==0 {p.move(to:CGPoint(x:x,y:y))} else {line(x,y)}
            }
            p.closeSubpath()
            dot(196,242,22);dot(316,242,22)
            p.move(to:CGPoint(x:222,y:289))
            p.addQuadCurve(to:CGPoint(x:290,y:289),control:CGPoint(x:256,y:339))
        }
        return p
    }

    func inked(_ page:CGImage)->CGImage {
        JourneyInk.canvas(page.width,page.height){ c in
            c.saveGState()
            c.translateBy(x:0,y:CGFloat(page.height));c.scaleBy(x:1,y:-1)
            c.draw(page,in:CGRect(x:0,y:0,width:page.width,height:page.height))
            c.restoreGState()
            c.setLineWidth(11);c.setLineJoin(.round);c.setLineCap(.round)
            c.setStrokeColor(JourneyInk.color(0x1E2C49));c.addPath(path);c.strokePath()
        }
    }
}

@MainActor struct JourneySketchPad:View {
    @Binding var history:JourneyInkHistory
    let tool:JourneyPaintTool
    let width:CGFloat
    let rgb:UInt32
    let mirror:Bool
    let grid:Bool
    let guide:JourneyArtGuide
    @State private var points=[CGPoint]()

    var body:some View {
        GeometryReader { proxy in
            ZStack {
                if grid {JourneyChecker()} else {Color.white}
                overlays
                Canvas { context,size in
                    context.draw(Image(decorative:history.page,scale:1),in:CGRect(origin:.zero,size:size))
                    if !points.isEmpty && tool != .fill {
                        let scale=size.width/CGFloat(JourneyInk.edge)
                        context.scaleBy(x:scale,y:scale)
                        if tool == .erase { context.blendMode = .clear }
                        paint(&context)
                        if mirror {
                            context.translateBy(x:CGFloat(JourneyInk.edge),y:0)
                            context.scaleBy(x:-1,y:1)
                            paint(&context)
                        }
                    }
                }
                .compositingGroup()
            }
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance:0).onChanged { value in
                guard tool != .fill else {return}
                let point=location(value.location,in:proxy.size)
                if let last=points.last,hypot(last.x-point.x,last.y-point.y)<0.8 {return}
                // Bound gesture memory even if a finger never leaves the screen.
                if points.count>=2048 {
                    points=stride(from:0,to:points.count,by:2).map {points[$0]}
                }
                points.append(point)
            }.onEnded { value in
                let point=location(value.location,in:proxy.size)
                if tool == .fill {
                    if let page=JourneyInk.fill(history.page,at:point,rgb:rgb) {history.push(page)}
                } else {
                    if points.last != point {points.append(point)}
                    history.push(JourneyInk.stroke(history.page,points:points,width:width,
                                                   rgb:tool == .erase ? nil:rgb,mirror:mirror))
                }
                points=[]
            })
        }
        .aspectRatio(1,contentMode:.fit)
        .clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:22,style:.continuous).stroke(JourneyPaint.line,lineWidth:1))
        .accessibilityElement(children:.ignore)
        .accessibilityLabel("Drawing canvas")
        .accessibilityHint(tool == .fill ? "Tap inside a shape to color it." : "Drag to draw or erase.")
        .accessibilityIdentifier("journey-sketch")
        .onDisappear {points=[]}
    }

    private func location(_ p:CGPoint,in size:CGSize) -> CGPoint {
        let edge=CGFloat(JourneyInk.edge)
        return CGPoint(x:min(edge-0.01,max(0,p.x*edge/max(size.width,1))),
                       y:min(edge-0.01,max(0,p.y*edge/max(size.height,1))))
    }

    private func paint(_ c:inout GraphicsContext) {
        guard let first=points.first else {return}
        let shade:GraphicsContext.Shading = .color(Color(cgColor:JourneyInk.color(rgb)))
        if points.count==1 {
            c.fill(Path(ellipseIn:CGRect(x:first.x-width/2,y:first.y-width/2,width:width,height:width)),with:shade)
        }else{
            var path=Path();path.addLines(points)
            c.stroke(path,with:shade,style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
        }
    }

    private var overlays:some View {
        Canvas { c,size in
            let scale=size.width/CGFloat(JourneyInk.edge)
            c.scaleBy(x:scale,y:scale)
            if mirror && tool != .fill {
                var line=Path();line.move(to:CGPoint(x:256,y:0));line.addLine(to:CGPoint(x:256,y:512))
                c.stroke(line,with:.color(JourneyPaint.teal.opacity(0.35)),style:StrokeStyle(lineWidth:2,dash:[8,8]))
            }
            if guide != .none {
                c.stroke(Path(guide.path),with:.color(JourneyPaint.teal.opacity(0.4)),
                         style:StrokeStyle(lineWidth:5,lineCap:.round,lineJoin:.round,dash:[7,10]))
            }
        }.allowsHitTesting(false)
    }
}
#endif
