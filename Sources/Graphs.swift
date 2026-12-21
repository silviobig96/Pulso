import SwiftUI

struct Trace: View {
    let r: Reading
    let metric: Metric
    let span: Double
    let mini: Bool
    var cursor: Double? = nil

    var body: some View {
        Canvas { ctx, size in
            let stats = SeriesStats(metric, r.series, seconds: span)
            let showLimit = !mini && (metric == .watts || metric == .input) && r.p.limitW.isFinite
            let high = stats.peak.isFinite ? stats.peak : 1
            var low = stats.low.isFinite ? min(0,stats.low) : 0
            var top = max(high,1)
            if mini, stats.low.isFinite {
                let padding = max(0.5,(high - stats.low)*0.14)
                top = high + padding
                low = stats.low - padding
            } else {
                if showLimit { top = max(top,r.p.limitW) }
                switch metric {
                case .cpu, .level: top = 100
                case .memory:
                    if r.p.totalGiB.isFinite { top = r.p.totalGiB }
                case .flow:
                    top = max(top,abs(low)) * 1.1
                    low = -top
                default: top = max(10,ceil(top * 1.10 / 5) * 5)
                }
            }
            let bottom = low, ceiling = top
            let start = r.p.timestamp - span
            func point(_ time: Double,_ value: Double) -> CGPoint {
                let x = CGFloat((time - start)/span) * size.width
                let y = CGFloat((ceiling-value)/(ceiling-bottom)) * size.height
                return CGPoint(x:x,y:y)
            }
            func guide(_ y: CGFloat,_ color: Color,_ dashed: Bool) {
                var rule = Path()
                rule.move(to:CGPoint(x:0,y:y))
                rule.addLine(to:CGPoint(x:size.width,y:y))
                ctx.stroke(rule,with:.color(color),style:StrokeStyle(lineWidth:1,dash:dashed ? [4,3] : []))
            }
            if !mini {
                for f: CGFloat in [0,0.25,0.5,0.75,1] { guide(f*size.height, .secondary.opacity(0.16),false) }
                if metric == .flow { guide(point(start,0).y, .secondary.opacity(0.6),true) }
                if showLimit { guide(point(start,r.p.limitW).y,amber.opacity(0.85),true) }
            }
            var path = Path()
            var end: CGPoint?
            var hasValue = false
            for s in r.series where s.timestamp >= start {
                let value = metric.value(s)
                guard value.isFinite else { end = nil; continue }
                let dot = point(s.timestamp,value)
                if end == nil { path.move(to:dot) } else { path.addLine(to:dot) }
                end = dot
                hasValue = true
            }
            guard hasValue else {
                let text = Text(mini ? "—" : "Sin lecturas en este intervalo").font(.caption).foregroundColor(.secondary)
                ctx.draw(text,at:CGPoint(x:size.width/2,y:size.height/2))
                return
            }
            let pen = StrokeStyle(lineWidth:mini ? 1.45 : 2,lineCap:.round,lineJoin:.round)
            ctx.stroke(path,with:.color(metric.tint),style:pen)
            if let end = end {
                let radius: CGFloat = mini ? 1.7 : 3
                let rect = CGRect(x:end.x-radius,y:end.y-radius,width:radius*2,height:radius*2)
                ctx.fill(Path(ellipseIn:rect),with:.color(metric.tint))
            }
            if let cursor = cursor {
                let x = point(cursor,0).x
                var hair = Path()
                hair.move(to:CGPoint(x:x,y:0))
                hair.addLine(to:CGPoint(x:x,y:size.height))
                ctx.stroke(hair,with:.color(.secondary.opacity(0.8)),lineWidth:1)
            }
        }
        .accessibilityLabel(Text("Historial de " + metric.name))
    }
}

struct DetailGraph: View {
    let r: Reading
    let metric: Metric
    let minutes: Int
    @State private var hover: Double?
    private var span: Double { Double(minutes)*60 }
    private var focus: PulseSample? {
        guard let hover = hover else { return nil }
        let target = r.p.timestamp - (1-hover)*span
        guard let begin = r.series.first, target >= begin.timestamp - 1 else { return nil }
        return r.series.filter { $0.timestamp >= r.p.timestamp - span }.min {
            abs($0.timestamp-target) < abs($1.timestamp-target)
        }
    }
    private func age(_ sample: PulseSample) -> String {
        let delta = Int(max(0,r.p.timestamp - sample.timestamp))
        return String(format:"Hace %d:%02d",delta/60,delta%60)
    }
    var body: some View {
        let stats = SeriesStats(metric,r.series,seconds:span)
        let probe = focus
        let current = probe ?? r.p
        let caption = probe.map { age($0) } ?? metric.note(r.p)
        VStack(alignment:.leading,spacing:8) {
            HStack(alignment:.center) {
                VStack(alignment:.leading,spacing:3) {
                    Label(metric.name,systemImage:metric.symbol).font(.callout.weight(.medium)).foregroundStyle(metric.tint)
                    Text(metric.format(metric.value(current)))
                        .font(.system(size:30,weight:.semibold,design:.rounded)).monospacedDigit()
                }
                Spacer()
                VStack(alignment:.trailing,spacing:5) {
                    Text("Media  " + metric.format(stats.mean))
                    Text("Pico  " + metric.format(stats.peak))
                }.font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            GeometryReader { geo in
                Trace(r:r,metric:metric,span:span,mini:false,cursor:probe?.timestamp)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let position):
                            hover = min(1,max(0,Double(position.x/max(1,geo.size.width))))
                        case .ended: hover = nil
                        }
                    }
            }.frame(height:77).padding(.horizontal,3)
            HStack {
                Text("−\(minutes) min")
                Spacer()
                if (metric == .watts || metric == .input) && r.p.limitW.isFinite && probe == nil {
                    Text("Límite " + r.limit).foregroundStyle(amber)
                } else {
                    Text(caption).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer()
                Text("Ahora")
            }.font(.caption).foregroundStyle(.secondary)
        }.padding(12).background(Color.secondary.opacity(0.08),in:RoundedRectangle(cornerRadius:13))
    }
}
