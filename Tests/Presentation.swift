import Foundation

// Run at build time on macOS. Uses synthetic numbers and never loads user preferences.
func verifyPresentation() {
    let keys = Metric.allCases
    precondition(keys.count == 10)
    precondition(Pins(saved:nil,legacyCompact:true).items == [.watts])
    precondition(Pins(saved:["cpu","cpu","future"],legacyCompact:false).items == [.cpu])
    precondition(Pins(saved:[],legacyCompact:false).items == Pins.standard)
    var p = PulseSample()
    p.loadW=19.1; p.cpu=9; p.ramGiB=17.5; p.cpuC=48; p.gpuC=42; p.batteryC=30
    p.percent=100; p.inputW=20; p.batteryW=0.9; p.cpuHotC=54; p.fastLoad=1
    for i in 1..<(1 << keys.count) {
        let chosen = keys.enumerated().filter { (i & (1 << $0.offset)) != 0 }.map { $0.element }
        var pins = Pins(saved:chosen.map(\.rawValue),legacyCompact:false)
        precondition(pins.items == chosen)
        precondition(!pins.title(p).isEmpty)
        pins.toggle(chosen[0])
        precondition(pins.items.count == max(1,chosen.count-1))
    }
    var test = Pins(saved:nil,legacyCompact:false)
    test.only(.gpuTemp)
    precondition(test.items == [.gpuTemp])
    test.toggle(.memory); test.move(.memory,by:-1)
    precondition(test.items == [.memory,.gpuTemp])
    test.move(.memory,by:-1)
    precondition(test.items == [.memory,.gpuTemp])
    var a=p, b=p, c=p
    a.timestamp=0; b.timestamp=10; c.timestamp=40
    a.loadW=20; b.loadW=40; c.loadW=80
    let stats = SeriesStats(.watts,[a,b,c],seconds:60)
    precondition(stats.mean==35 && stats.peak==80 && stats.low==20)
    precondition(SeriesStats(.watts,[a,b,c],seconds:15).mean==40)
    a.cpuC=Double.nan; b.cpuC=Double.nan; c.cpuC=Double.nan
    precondition(SeriesStats(.cpuTemp,[a,b,c],seconds:60).mean.isNaN)
    precondition(Metric.cpuTemp.format(c.cpuC) == "—")
    print("Pulso · Combinaciones de barra, migración y gráficas verificadas")
}
