import Foundation

// Run at build time on macOS. Uses synthetic numbers and never loads user preferences.
func verifyPresentation() {
    verifyExtras()
    let keys = Metric.allCases
    precondition(keys.count == 10)
    precondition(Pins(saved:nil,legacyCompact:true).items == [.watts])
    precondition(Pins(saved:["cpu","cpu","future"],legacyCompact:false).items == [.cpu])
    precondition(Pins(saved:[],legacyCompact:false).items == Pins.standard)
    var p = PulseSample()
    p.hasBattery=1; p.chip=22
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
    var desktop = p
    desktop.hasBattery=0; desktop.gpuC=Double.nan; desktop.loadW=Double.nan
    let single = Pins(saved:["level"],legacyCompact:false)
    precondition(single.visible(desktop).items == [.cpu] && single.visible(p).items == [.level])
    precondition(test.visible(desktop).items == [.memory] && test.items == [.memory,.gpuTemp])
    precondition(!Metric.input.available(desktop) && !Metric.flow.available(desktop))
    precondition(!Metric.batteryTemp.available(desktop) && !Metric.watts.available(desktop))
    precondition(chipName(22) == "Apple M2 Max" && chipName(181) == "Apple A18 Pro")
    precondition(chipName(60) == "Apple M6" && chipName(99) == "Apple Silicon")
    var h = PulseHardware()
    h.coresE=4; h.coresP=8; h.verified=1
    h.fan0=Double.nan; h.fan1=Double.nan; h.cycles=24381
    let report = compatibilityReport(p,h,major:15)
    precondition(report.contains("4/8/0") && report.contains("Apple M2 Max"))
    precondition(!report.contains("24381") && !report.contains("19,1") && !report.contains("/Users"))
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

func verifyExtras() {
    var point = AppPoint(time:300)
    var sample = PulseProcess()
    sample.cpu = 5; sample.watts = 2; sample.memory = 256
    point.add(sample); point.add(sample)
    precondition(point.cpu == 10 && point.watts == 4 && point.memory == 512)
    var row = AppRow(id:"Editor",current:point)
    precondition(row.rise.isNaN)
    row.samples = [AppPoint(time:0,cpu:5,memory:256,watts:1),point]
    precondition(row.rise == 3 && Order.change.score(row) == 3)
    precondition(row.recorded(.watts) == 300)
    row.samples = [AppPoint(time:0),AppPoint(time:295,watts:1),point]
    precondition(row.rise.isNaN && row.recorded(.watts) == 5)
    row.samples = [AppPoint(time:0),AppPoint(time:10,watts:1),point]
    precondition(row.rise == 3 && row.recorded(.change) == 290)
    row.samples = [AppPoint(time:0),point]
    precondition(row.rise.isNaN && row.recorded(.watts) == 0)
    let db = HistoryStore(path:":memory:")
    var p = PulseSample()
    p.timestamp = 1; p.loadW = 36; p.cpuC = 41; p.cpuHotC = 65
    db.record(p,dt:10,apps:["=A1":0.1],day:1000)
    precondition(db.snapshot(1000).total(1).seconds == 10)
    p.timestamp = 302
    db.record(p,dt:10,apps:["=A1":0.1],day:1000)
    p.timestamp = 605
    db.record(p,dt:10,apps:["=A1":0.1],day:1000)
    db.record(p,dt:20,apps:[:],day:1001)
    let view = db.snapshot(1001)
    precondition(view.error.isEmpty && view.days.count == 2)
    precondition(view.total(1).seconds == 20 && view.total(1,previous:true).seconds == 30)
    precondition(view.total(7).temperature == 41 && view.total(30).hot == 65)
    precondition(abs(view.total(7).wh-0.5)<0.0001 && view.top(7).count==1)
    precondition(view.csv.contains("\"'=A1\""))
    p.timestamp = 930
    db.record(p,dt:10,apps:[:],day:1100)
    precondition(db.snapshot(1100).days.count == 1)
    db.close()
    print("Pulso · Agregación, SQLite en memoria y CSV verificados")
}
