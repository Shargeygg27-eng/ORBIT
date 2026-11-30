import SwiftUI

private func introEase(_ value: Double) -> Double {
    let v = min(1, max(0, value))
    return v*v*(3-2*v)
}
struct OrbitBinaryRain: View {
    let centerY: CGFloat
    let planetRadius: CGFloat
    @State private var began = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/60)) { tick in
            Canvas { context, size in
                let t = max(0, tick.date.timeIntervalSince(began))
                let a = introEase(t/0.8)
                let center = CGPoint(x: size.width/2, y: centerY)
                let wave = CGFloat(max(0,t-1.6))*size.width*0.52
                let cols = min(32, Int(size.width/17)+1)
                let zero = context.resolve(Text("0").font(.system(size: 9, design: .monospaced)).foregroundStyle(Color(red: 0.73, green: 0.67, blue: 0.86)))
                let one = context.resolve(Text("1").font(.system(size: 9, design: .monospaced)).foregroundStyle(Color(red: 0.73, green: 0.67, blue: 0.86)))
                for j in 0..<cols {
                    let x = CGFloat(j)*17+8
                    let head = (Double(j)*91.73+t*Double(36+j%5*12)).truncatingRemainder(dividingBy: Double(size.height+220))-20
                    for k in 0..<19 {
                        let y = CGFloat(head)-CGFloat(k)*13
                        let dx = x-center.x, dy = y-center.y
                        let distance = hypot(dx, dy)
                        let delta = Double((distance-wave)/21)
                        let bend: CGFloat = t>1.6 && t<3.6 ? CGFloat(exp(-delta*delta))*14 : 0
                        let alpha = (1-Double(k)/19)*0.32*a
                        let value = (j*7+k*19+Int(t*2+Double(j)*0.4))%3 == 0 ? "1" : "0"
                        var glyphContext = context
                        glyphContext.opacity = alpha
                        glyphContext.draw(value == "1" ? one : zero, at: CGPoint(x: x+dx/max(1,distance)*bend,y: y+dy/max(1,distance)*bend))
                    }
                }
                if t>1.6 && t<3.6 {
                    let alpha = 0.16*sin(Double.pi*min(1,(t-1.6)/2))
                    context.stroke(Path(ellipseIn: CGRect(x:center.x-wave,y:center.y-wave,width:wave*2,height:wave*2)),with:.color(Color.purple.opacity(max(0,alpha))),lineWidth:1)
                }
            }
        }.accessibilityHidden(true)
    }
}
struct OrbitWordmark: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width/310, rect.height/64)
        let offset = CGPoint(x: rect.midX-155*scale, y: rect.midY-32*scale)
        func p(_ x: CGFloat,_ y: CGFloat) -> CGPoint { CGPoint(x: offset.x+x*scale,y: offset.y+y*scale) }
        var a = Path()
        a.move(to:p(47,13)); a.addQuadCurve(to:p(12,13),control:p(29,-2)); a.addQuadCurve(to:p(12,49),control:p(-4,31)); a.addQuadCurve(to:p(49,45),control:p(30,65))
        a.move(to:p(50,20)); a.addLine(to:p(50,37))
        a.move(to:p(76,53)); a.addLine(to:p(76,9)); a.addLine(to:p(103,9)); a.addQuadCurve(to:p(122,22),control:p(122,9)); a.addQuadCurve(to:p(103,35),control:p(122,35)); a.addLine(to:p(76,35)); a.move(to:p(101,35)); a.addLine(to:p(125,53))
        a.move(to:p(145,53)); a.addLine(to:p(145,9)); a.addLine(to:p(171,9)); a.addQuadCurve(to:p(187,20),control:p(187,9)); a.addQuadCurve(to:p(171,31),control:p(187,31)); a.addLine(to:p(145,31)); a.move(to:p(171,31)); a.addQuadCurve(to:p(191,42),control:p(191,31)); a.addQuadCurve(to:p(171,53),control:p(191,53)); a.addLine(to:p(145,53))
        a.move(to:p(220,9)); a.addLine(to:p(220,53)); a.move(to:p(212,9)); a.addLine(to:p(228,9)); a.move(to:p(212,53)); a.addLine(to:p(228,53))
        a.move(to:p(249,9)); a.addLine(to:p(305,9)); a.move(to:p(277,9)); a.addLine(to:p(277,53))
        return a
    }
}
struct OrbitIntroForeground: View {
    let centerY: CGFloat
    let planetRadius: CGFloat
    @State private var began = Date()
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0/60)) { tick in
            GeometryReader { geo in
                let t = max(0,tick.date.timeIntervalSince(began))
                let reveal = introEase((t-1.8)/0.85)
                let r = planetRadius
                ZStack {
                    Ellipse().trim(from: 0, to: CGFloat(introEase((t-0.8)/1.2)))
                        .stroke(Color(red:0.80,green:0.72,blue:0.96).opacity(0.44),lineWidth:0.8)
                        .frame(width:r*3.1,height:r*0.58).rotationEffect(.degrees(-25))
                        .position(x:geo.size.width/2,y:centerY)
                    if t>0.5 && t<2.1 {
                        let y = -r+2*r*CGFloat((t-0.5)/1.6)
                        VStack(spacing:0) {
                            LinearGradient(colors:[.clear,Color.purple.opacity(0.20)],startPoint:.top,endPoint:.bottom).frame(height:24)
                            Rectangle().fill(Color.white.opacity(0.64)).frame(height:0.8)
                        }.frame(width:r*2).offset(y:y).frame(width:r*2,height:r*2).clipShape(Circle())
                            .position(x:geo.size.width/2,y:centerY)
                    }
                    ZStack {
                        OrbitWordmark().stroke(LinearGradient(colors:[.white,Color(red:0.80,green:0.76,blue:0.90),Color(red:0.55,green:0.49,blue:0.65)],startPoint:.top,endPoint:.bottom),style:StrokeStyle(lineWidth:2.6,lineCap:.square,lineJoin:.round))
                        GeometryReader { logo in
                            Ellipse().stroke(Color(red:0.83,green:0.74,blue:0.97).opacity(0.72),lineWidth:0.7)
                                .frame(width:logo.size.width*0.23,height:logo.size.width*0.055).rotationEffect(.degrees(-32))
                                .position(x:logo.size.width*0.09,y:logo.size.height*0.48)
                        }
                    }.frame(width:min(280,geo.size.width*0.70),height:62)
                        .shadow(color:Color.purple.opacity(0.45+0.2*exp(-pow((t-2.85)/0.3,2))),radius:13)
                        .opacity(reveal).scaleEffect(0.94+0.06*reveal)
                        .position(x:geo.size.width/2,y:geo.size.height*0.73)
                }
            }
        }.accessibilityHidden(true)
    }
}
