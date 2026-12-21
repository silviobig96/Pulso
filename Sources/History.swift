import Foundation
import SQLite3

struct DayTotal {
    var day: Int
    var seconds = 0.0, wh = 0.0, peak = 0.0, degrees = 0.0, thermalSeconds = 0.0, hot = 0.0
    var mean: Double { seconds > 0 ? wh*3600/seconds : .nan }
    var temperature: Double { thermalSeconds > 0 ? degrees/thermalSeconds : .nan }
    var date: String {
        let parts = Calendar.utc.dateComponents([.year,.month,.day], from: Date(timeIntervalSince1970: Double(day)*86400))
        return String(format:"%04d-%02d-%02d",parts.year ?? 0,parts.month ?? 0,parts.day ?? 0)
    }
    static func today(_ now: Date = Date()) -> Int {
        let offset = TimeZone.current.secondsFromGMT(for:now)
        return Int(floor((now.timeIntervalSince1970 + Double(offset))/86400))
    }
    mutating func merge(_ x: DayTotal) {
        seconds += x.seconds; wh += x.wh; peak = max(peak,x.peak)
        degrees += x.degrees; thermalSeconds += x.thermalSeconds; hot = max(hot,x.hot)
    }
    mutating func add(_ p: PulseSample,dt: Double) {
        guard dt > 0, p.loadW.isFinite else { return }
        seconds += dt; wh += p.loadW * dt / 3600; peak = max(peak,p.loadW)
        if p.cpuC.isFinite { degrees += p.cpuC * dt; thermalSeconds += dt }
        if p.cpuHotC.isFinite { hot = max(hot,p.cpuHotC) }
    }
}
private extension Calendar {
    static var utc: Calendar {
        var value = Calendar(identifier:.gregorian)
        value.timeZone = TimeZone(secondsFromGMT:0)!
        return value
    }
}

struct HistoryData {
    var today = 0
    var days: [DayTotal] = []
    var apps: [Int:[String:Double]] = [:]
    var error = ""
    func total(_ span: Int,previous: Bool = false) -> DayTotal {
        let end = today - (previous ? span : 0)
        var result = DayTotal(day:end)
        for d in days where d.day <= end && d.day > end-span { result.merge(d) }
        return result
    }
    func top(_ span: Int) -> [(key:String,value:Double)] {
        var sums = [String:Double]()
        for (day,rows) in apps where day > today-span && day <= today {
            for (name,wh) in rows { sums[name,default:0] += wh }
        }
        return Array(sums.sorted { $0.value > $1.value }.prefix(5))
    }
    var csv: String {
        var result = "fecha,horas,Wh,W_medios,W_pico,CPU_media_C,CPU_max_C,app,Wh_atribuidos\n"
        func number(_ x: Double) -> String { x.isFinite ? String(x) : "" }
        for d in days.sorted(by:{ $0.day < $1.day }) {
            let cols = [d.seconds/3600,d.wh,d.mean,d.peak,d.temperature,d.hot > 0 ? d.hot : .nan]
            result += d.date + "," + cols.map(number).joined(separator:",") + ",,\n"
            for (name,wh) in (apps[d.day] ?? [:]).sorted(by:{ $0.key < $1.key }) {
                let raw = name.trimmingCharacters(in:.whitespacesAndNewlines)
                let prefix = raw.first.map { "=+-@".contains($0) } == true ? "'" : ""
                let label = prefix + raw.replacingOccurrences(of:"\"",with:"\"\"")
                result += d.date + ",,,,,,,\"" + label + "\"," + number(wh) + "\n"
            }
        }
        return result
    }
}

private enum StoreError: Error { case sqlite }
/// One connection on the sampler's utility queue. No raw samples on disk.
final class HistoryStore {
    private var db: OpaquePointer?
    private var pending: DayTotal?
    private var names = [String:Double]()
    private var lastWrite = 0.0
    private var retryAt = 0.0
    private var lastDay = -1
    private var cache: HistoryData?
    private let customPath: String?
    private(set) var error = ""
    init(path: String? = nil) { customPath = path }
    deinit { if let handle = db { sqlite3_close(handle) } }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db,sql,nil,nil,nil) == SQLITE_OK else { throw StoreError.sqlite }
    }
    private func statement(_ sql: String) throws -> OpaquePointer {
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db,sql,-1,&st,nil) == SQLITE_OK, let row = st else { throw StoreError.sqlite }
        return row
    }
    private func open() throws {
        if db != nil { return }
        let path: String
        if let customPath = customPath { path = customPath }
        else {
            let base = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
            let dir = base.appendingPathComponent("Pulso/Historial",isDirectory:true)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            path = dir.appendingPathComponent("consumo.sqlite3").path
        }
        do {
            guard sqlite3_open(path,&db) == SQLITE_OK else { throw StoreError.sqlite }
            sqlite3_busy_timeout(db,300)
            try execute("PRAGMA cache_size=-256")
            try execute("CREATE TABLE IF NOT EXISTS days(day INTEGER PRIMARY KEY,s REAL,wh REAL,peak REAL,degrees REAL,thermal REAL,hot REAL)")
            try execute("CREATE TABLE IF NOT EXISTS apps(day INTEGER,name TEXT,wh REAL,PRIMARY KEY(day,name)) WITHOUT ROWID")
        } catch {
            if let handle = db { sqlite3_close(handle) }
            db = nil
            throw error
        }
    }
    private func write(_ d: DayTotal) throws {
        let st = try statement("INSERT INTO days VALUES(?,?,?,?,?,?,?) ON CONFLICT(day) DO UPDATE SET s=s+excluded.s,wh=wh+excluded.wh,peak=max(peak,excluded.peak),degrees=degrees+excluded.degrees,thermal=thermal+excluded.thermal,hot=max(hot,excluded.hot)")
        defer { sqlite3_finalize(st) }
        sqlite3_bind_int(st,1,Int32(d.day))
        for (i,v) in [d.seconds,d.wh,d.peak,d.degrees,d.thermalSeconds,d.hot].enumerated() {
            sqlite3_bind_double(st,Int32(i+2),v)
        }
        guard sqlite3_step(st) == SQLITE_DONE else { throw StoreError.sqlite }
        if names.isEmpty { return }
        let app = try statement("INSERT INTO apps VALUES(?,?,?) ON CONFLICT(day,name) DO UPDATE SET wh=wh+excluded.wh")
        defer { sqlite3_finalize(app) }
        for (name,wh) in names {
            sqlite3_reset(app)
            sqlite3_bind_int(app,1,Int32(d.day))
            let code = name.withCString { text -> Int32 in
                guard sqlite3_bind_text(app,2,text,-1,nil) == SQLITE_OK else { return SQLITE_ERROR }
                sqlite3_bind_double(app,3,wh)
                let rc = sqlite3_step(app)
                sqlite3_reset(app)
                sqlite3_clear_bindings(app)
                return rc
            }
            guard code == SQLITE_DONE else { throw StoreError.sqlite }
        }
    }
    private func flush(_ now: Double) throws {
        guard let d = pending else { return }
        try open()
        try execute("BEGIN IMMEDIATE")
        do {
            try write(d)
            if lastDay != d.day {
                try execute("DELETE FROM days WHERE day < \(d.day-89)")
                try execute("DELETE FROM apps WHERE day < \(d.day-89)")
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
        lastDay = d.day; lastWrite = now; pending = nil; names.removeAll(); cache = nil
        error = ""
    }
    func record(_ p: PulseSample,dt: Double,apps: [String:Double],day: Int) {
        guard dt > 0, p.loadW.isFinite else { return }
        if let d = pending, d.day != day && p.timestamp < retryAt { return }
        do {
            if let d = pending, d.day != day { try flush(p.timestamp) }
            if pending == nil { pending = DayTotal(day:day) }
            pending?.add(p,dt:dt)
            for (key,value) in apps where value > 0 && (names.count < 256 || names[key] != nil) {
                names[key,default:0] += value
            }
            if lastWrite == 0 { lastWrite = p.timestamp }
            if p.timestamp-lastWrite >= 300 { try flush(p.timestamp) }
        } catch {
            retryAt = p.timestamp + 300
            lastWrite = p.timestamp
            self.error = "No se pudo guardar el historial local."
        }
    }
    private func load(_ today: Int) throws -> HistoryData {
        try open()
        var data = HistoryData(today:today)
        let days = try statement("SELECT day,s,wh,peak,degrees,thermal,hot FROM days WHERE day BETWEEN \(today-89) AND \(today) ORDER BY day DESC")
        defer { sqlite3_finalize(days) }
        var rc = sqlite3_step(days)
        while rc == SQLITE_ROW {
            let v = (1...6).map { sqlite3_column_double(days,Int32($0)) }
            data.days.append(DayTotal(day:Int(sqlite3_column_int(days,0)),seconds:v[0],wh:v[1],peak:v[2],degrees:v[3],thermalSeconds:v[4],hot:v[5]))
            rc = sqlite3_step(days)
        }
        guard rc == SQLITE_DONE else { throw StoreError.sqlite }
        let byApp = try statement("SELECT day,name,wh FROM apps WHERE day BETWEEN \(today-89) AND \(today) ORDER BY day DESC LIMIT 23040")
        defer { sqlite3_finalize(byApp) }
        rc = sqlite3_step(byApp)
        while rc == SQLITE_ROW {
            if let name = sqlite3_column_text(byApp,1) {
                data.apps[Int(sqlite3_column_int(byApp,0)),default:[:]][String(cString:name)] = sqlite3_column_double(byApp,2)
            }
            rc = sqlite3_step(byApp)
        }
        guard rc == SQLITE_DONE else { throw StoreError.sqlite }
        return data
    }
    func snapshot(_ today: Int) -> HistoryData {
        do {
            if cache?.today != today { cache = try load(today) }
            var data = cache ?? HistoryData(today:today)
            if let d = pending {
                if let i = data.days.firstIndex(where:{ $0.day == d.day }) { data.days[i].merge(d) }
                else { data.days.insert(d,at:0) }
                for (key,value) in names { data.apps[d.day,default:[:]][key,default:0] += value }
            }
            data.error = error
            return data
        } catch { return HistoryData(error:"No se pudo leer el historial local.") }
    }
    func close() {
        do { try flush(0) }
        catch { self.error = "No se pudo guardar el historial local." }
        if let handle = db { sqlite3_close(handle) }
        db = nil; cache = nil; lastWrite = 0
    }
    func releaseCache() { cache = nil }
}
