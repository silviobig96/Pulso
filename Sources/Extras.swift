import Foundation

enum SectionID: String, CaseIterable, Identifiable {
    case mac = "Mac", apps = "Apps", device = "Equipo", shift = "Jornada", history = "Historial"
    var id: String { rawValue }
}

struct AppPoint {
    let time: Double
    var cpu = Double.nan, memory = 0.0, watts = Double.nan
    mutating func add(_ row: PulseProcess) {
        if row.cpu.isFinite { cpu = (cpu.isFinite ? cpu : 0) + row.cpu }
        if row.watts.isFinite { watts = (watts.isFinite ? watts : 0) + row.watts }
        memory += row.memory
    }
}
struct AppRow: Identifiable {
    let id: String
    var current: AppPoint
    var awake = false
    var processes = 0
    var samples: [AppPoint] = []
    func recorded(_ order: Order) -> Double {
        guard let first = samples.first(where:{ order.value($0).isFinite }) else { return 0 }
        return max(0,current.time - first.time)
    }
    var rise: Double {
        guard current.watts.isFinite,
              let old = samples.first(where:{ $0.watts.isFinite }),
              (280.0...310.0).contains(current.time-old.time) else { return .nan }
        return current.watts - old.watts
    }
}
enum Order: String, CaseIterable, Identifiable {
    case watts = "Watts", cpu = "CPU", memory = "RAM", change = "Δ 5 min", awake = "Vigilia"
    var id: String { rawValue }
    func value(_ p: AppPoint) -> Double {
        switch self {
        case .memory: return p.memory
        case .cpu, .awake: return p.cpu
        default: return p.watts
        }
    }
    func score(_ a: AppRow) -> Double {
        let v = self == .change ? a.rise : value(a.current)
        return v.isFinite ? v : -.infinity
    }
    func format(_ v: Double) -> String {
        switch self {
        case .memory: return v >= 1024 ? qty(v/1024," GiB") : qty(v," MiB",0)
        case .cpu, .awake: return qty(v," %")
        default: return qty(v," W")
        }
    }
}
final class AppTracker {
    private var last = -Double.infinity
    private var tracks = [String:[AppPoint]]()
    private(set) var rows = [AppRow]()
    private(set) var warning = ""
    private var sawEnergy = false
    private var previousLogging = false
    func reset() {
        guard last.isFinite else { return }
        pulsoAppsReset()
        last = -.infinity; rows = []; tracks = [:]; warning = ""
        sawEnergy = false; previousLogging = false
    }
    func scan(_ now: Double,visible: Bool,logging: Bool) -> [String:Double] {
        if !logging { previousLogging = false }
        guard now-last >= (visible ? 1.7 : 14.5) else { return [:] }
        let n = pulsoApps(now)
        last = now
        var groups = [String:AppRow](), energy = [String:Double]()
        for i in 0..<n {
            let proc = pulsoProcess(i)
            guard let label = proc.label else { continue }
            let key = String(cString:label)
            if key.isEmpty { continue }
            if proc.watts > 0 { sawEnergy = true }
            var app = groups[key] ?? AppRow(id:key,current:AppPoint(time:now))
            app.current.add(proc)
            app.awake = app.awake || proc.awake != 0
            app.processes += 1
            groups[key] = app
            if logging && previousLogging && proc.watts > 0 {
                energy[key,default:0] += proc.watts * proc.seconds / 3600
            }
        }
        previousLogging = logging
        var fresh = Array(groups.values)
        if !sawEnergy {
            for i in fresh.indices { fresh[i].current.watts = .nan }
        }
        // Keep up to 96 active groups. At most 64 points per group.
        fresh.sort { a,b in
            func priority(_ r: AppRow) -> Double {
                (r.awake ? 1000 : 0) + (r.current.cpu.isFinite ? r.current.cpu : 0) +
                (r.current.watts.isFinite ? r.current.watts*5 : 0) + r.current.memory/512
            }
            return priority(a) > priority(b)
        }
        var next = [String:[AppPoint]]()
        for i in fresh.indices.prefix(96) {
            let key = fresh[i].id
            var line = tracks[key] ?? []
            line.removeAll { now - $0.time > 310 }
            if let tail = line.last, now-tail.time < 4.5 {
                fresh[i].samples = line + [fresh[i].current]
            } else {
                line.append(fresh[i].current)
                if line.count > 64 { line.removeFirst() }
                fresh[i].samples = line
            }
            next[key] = line
        }
        tracks = next
        rows = fresh
        warning = fresh.filter { $0.rise >= 5 }.max { $0.rise < $1.rise }
            .map { $0.id + " subió " + qty($0.rise," W") + " en unos 5 min" } ?? ""
        return energy
    }
}

struct ExtendedReading {
    var apps: [AppRow] = []
    var hardware: PulseHardware?
    var plan: PulsePlan?
    var history: HistoryData?
    var warning = ""
    var active = false
}
struct Station {
    var hours = 8.0, capacity = 1024.0, percent = 100.0, efficiency = 90.0, others = 0.0
    init(_ defaults: UserDefaults) {
        func value(_ key: String,_ fallback: Double,_ limits: ClosedRange<Double>) -> Double {
            guard let n = defaults.object(forKey:key) as? NSNumber, limits.contains(n.doubleValue) else { return fallback }
            return n.doubleValue
        }
        hours = value("workHours",8,1...24)
        capacity = value("capacityWh",1024,1...50000)
        percent = value("stationPct",100,0...100)
        efficiency = value("efficiencyPct",90,10...100)
        others = value("extraWatts",0,0...5000)
    }
}

/// Owned by the sampler queue. No timer or worker per feature.
final class Extensions {
    private let prefs = UserDefaults.standard
    private let tracker = AppTracker()
    private let store = HistoryStore()
    private var logging = false
    private var previousDay = 0
    private var previous: PulseSample?
    private var device: PulseHardware?
    private var deviceTime = -Double.infinity
    private var running = false
    private var duration = 0.0, energy = 0.0, drained = 0.0
    private var previousSource: PulseSample?
    private var station = Station(.standard)
    private(set) var page: SectionID?
    func show(_ next: SectionID?) {
        page = next
        if next != .apps && !prefs.bool(forKey:"trackApps") { tracker.reset() }
        if next != .device && device != nil {
            pulsoHardwareReset(); device = nil; deviceTime = -.infinity
        }
        if next != .history { store.releaseCache() }
    }
    func pause() {
        previous = nil; previousSource = nil; tracker.reset()
        device = nil; deviceTime = -.infinity
        pulsoHardwareReset()
        store.close(); logging = false
    }
    func restart(_ on: Bool) {
        running = on; duration = 0; energy = 0; drained = 0
        previousSource = nil; station = Station(prefs)
    }
    func syncStation() { station = Station(prefs); drained = 0; previousSource = nil }
    func collect(_ p: PulseSample,_ t: PulseTrend) -> ExtendedReading {
        var result = ExtendedReading()
        let now = p.timestamp
        let bg = prefs.bool(forKey:"trackApps")
        let save = prefs.bool(forKey:"historyEnabled")
        let saveApps = save && bg && prefs.bool(forKey:"historyApps")
        var shares = [String:Double]()
        if page == .apps || bg {
            shares = tracker.scan(now,visible:page == .apps,logging:saveApps)
            if page == .apps { result.apps = tracker.rows }
        } else { tracker.reset() }
        if page == .device {
            if now-deviceTime >= 3.8 {
                device = pulsoHardware(now,prefs.bool(forKey:"clocks") ? 1 : 0)
                deviceTime = now
            }
            result.hardware = device
        }
        if save {
            let day = DayTotal.today()
            if logging, let old = previous {
                let dt = pulsoDelta(old.timestamp,now)
                if previousDay == day {
                    store.record(old,dt:dt,apps:shares,day:day)
                } else {
                    let date = Date()
                    let sinceMidnight = date.timeIntervalSince(Calendar.current.startOfDay(for:date))
                    let after = min(max(0,sinceMidnight),dt)
                    store.record(old,dt:dt-after,apps:[:],day:previousDay)
                    store.record(old,dt:after,apps:shares,day:day)
                }
            }
            previousDay = day
            if page == .history { result.history = store.snapshot(day) }
        } else if logging { store.close() }
        logging = save
        previous = p
        if running || page == .shift {
            if !running { station = Station(prefs) }
            let config = station
            if running, let old = previousSource, old.loadW.isFinite {
                let dt = pulsoDelta(old.timestamp,now)
                energy += old.loadW * dt/3600; duration += dt
                let output = max(old.loadW,old.inputW.isFinite ? old.inputW : 0)
                drained += (output+config.others)*dt/36/config.efficiency
            }
            previousSource = running ? p : nil
            let left = max(0,config.percent-100*drained/config.capacity)
            let load = t.meanLoad.isFinite ? t.meanLoad : p.loadW
            let input = t.meanInput.isFinite ? t.meanInput : p.inputW
            let plan = pulsoForecast(duration,energy,load,input,config.hours,config.capacity,left,config.efficiency,config.others)
            result.plan = plan; result.active = running
            if running && plan.remaining < plan.finishWh { result.warning = "La reserva estimada no cubre la jornada" }
        }
        if prefs.bool(forKey:"powerAlerts") {
            let budget = prefs.double(forKey:"budget")
            if budget > 0 && t.elapsed >= 60 && t.meanLoad > budget { result.warning = "Media por encima de " + qty(budget," W",0) }
            if !tracker.warning.isEmpty { result.warning = tracker.warning }
            if t.state == 5 { result.warning = "Cerca del límite de la fuente" }
            if t.state == 4 || t.state == 6 { result.warning = "La batería aporta energía con la fuente conectada" }
        } else { result.warning = "" }
        return result
    }
}
