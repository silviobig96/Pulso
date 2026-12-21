import AppKit
import SwiftUI

let aqua = Color(red: 0.02, green: 0.62, blue: 0.59)
let amber = Color.orange

func qty(_ v: Double, _ unit: String = "", _ decimals: Int = 1) -> String {
    guard v.isFinite else { return "—" }
    let format = decimals == 0 ? "%.0f" : "%.1f"
    return String(format: format, v).replacingOccurrences(of: ".", with: ",") + unit
}
func batteryText(_ v: Double) -> String {
    guard v.isFinite else { return "Sin lectura" }
    if abs(v) < 0.25 { return "En reposo" }
    return (v < 0 ? "Aporta " : "Recibe ") + qty(abs(v), " W")
}
func heatName() -> String {
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: return "Normal"
    case .fair: return "Moderado"
    case .serious: return "Elevado"
    case .critical: return "Crítico"
    @unknown default: return "Sin datos"
    }
}

struct Reading {
    let p: PulseSample
    let t: PulseTrend
    let heat: String
    let series: [PulseSample]
    var extra = ExtendedReading()
    var limit: String { qty(p.limitW, " W", 0) }
    var battery: String { qty(p.percent, "%", 0) }
    var fast: Bool { p.fastLoad != 0 && (p.external == 0 || p.fastInput != 0) && p.fastBattery != 0 }
    var headline: String {
        switch t.state {
        case 1: return "Funcionando con batería"
        case 2: return "Midiendo el balance"
        case 3: return "Sin descarga sostenida"
        case 4: return "La batería está aportando energía"
        case 5: return "Poco margen de potencia"
        case 6: return "Posible falta de potencia"
        case 7: return "Falta el flujo de batería"
        default: return "Fuente sin identificar"
        }
    }
    var explanation: String {
        switch t.state {
        case 1: return "Conecta la fuente para comprobar si cubre tu trabajo."
        case 2: return "Primera evaluación en " + String(Int(ceil(max(0,180-t.elapsed)))) + " s. Sigue trabajando como siempre."
        case 3: return "La fuente parece suficiente para la tarea observada."
        case 4: return "Revisa la tendencia del porcentaje y la carga optimizada de macOS."
        case 5: return "Estás cerca del límite, sin descarga media apreciable."
        case 6: return "Hay descarga sostenida cerca del límite. Si continúa, prueba un cable de 5 A."
        case 7: return "Observa el porcentaje durante 10 a 15 min para evaluar la fuente."
        default: return "Verifica la conexión. No hay datos para evaluar el balance."
        }
    }
    var accent: Color {
        switch t.state {
        case 3: return aqua
        case 4,5,6: return amber
        default: return .secondary
        }
    }
}

enum Metric: String, CaseIterable, Identifiable {
    case watts, cpu, memory, cpuTemp, gpuTemp, batteryTemp, hottest, input, flow, level
    var id: String { rawValue }
    var name: String {
        switch self {
        case .watts: return "Consumo de la Mac"
        case .cpu: return "Uso de CPU"
        case .memory: return "Memoria usada"
        case .cpuTemp: return "CPU · media"
        case .hottest: return "CPU · máxima"
        case .gpuTemp: return "GPU"
        case .batteryTemp: return "Batería · temperatura"
        case .input: return "Entrada de corriente"
        case .flow: return "Flujo de batería"
        case .level: return "Nivel de batería"
        }
    }
    var tag: String {
        switch self {
        case .watts: return ""
        case .cpu: return "CPU"
        case .memory: return "RAM"
        case .cpuTemp: return "CPU"
        case .hottest: return "Máx"
        case .gpuTemp: return "GPU"
        case .batteryTemp: return "Bat"
        case .input: return "In"
        case .flow: return "ΔBat"
        case .level: return "Bat"
        }
    }
    var tint: Color {
        switch self {
        case .watts: return aqua
        case .cpu: return .blue
        case .memory: return .purple
        case .cpuTemp: return .orange
        case .hottest: return .red
        case .gpuTemp: return .pink
        case .batteryTemp: return .teal
        case .input: return .indigo
        case .flow: return .cyan
        case .level: return .green
        }
    }
    var symbol: String {
        switch self {
        case .watts: return "waveform.path.ecg"
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .cpuTemp, .hottest: return "thermometer.medium"
        case .gpuTemp: return "square.3.layers.3d"
        case .batteryTemp: return "thermometer.sun"
        case .input: return "powerplug"
        case .flow: return "arrow.left.arrow.right"
        case .level: return "battery.75"
        }
    }
    func value(_ p: PulseSample) -> Double {
        switch self {
        case .watts: return p.loadW
        case .cpu: return p.cpu
        case .memory: return p.ramGiB
        case .cpuTemp: return p.cpuC
        case .gpuTemp: return p.gpuC
        case .batteryTemp: return p.batteryC
        case .hottest: return p.cpuHotC
        case .input: return p.inputW
        case .flow: return p.batteryW
        case .level: return p.percent
        }
    }
    func format(_ n: Double, small: Bool = false) -> String {
        guard n.isFinite else { return "—" }
        switch self {
        case .cpu, .level: return qty(n, "%", 0)
        case .memory: return qty(n, small ? "G" : " GiB")
        case .cpuTemp, .gpuTemp, .batteryTemp, .hottest:
            return qty(n, small ? "°" : " °C", small ? 0 : 1)
        case .flow: return (n > 0.05 ? "+" : "") + qty(n, small ? "W" : " W")
        default: return qty(n, small ? "W" : " W")
        }
    }
    func status(_ p: PulseSample) -> String {
        let slow = (self == .watts && p.fastLoad == 0) || (self == .input && p.fastInput == 0)
        let prefix = slow && value(p).isFinite ? "≈" : ""
        let label = tag.isEmpty && !value(p).isFinite ? "W " : (tag.isEmpty ? "" : tag + " ")
        return label + prefix + format(value(p),small:true)
    }
    func note(_ p: PulseSample) -> String {
        guard value(p).isFinite else { return "Sensor inactivo o sin lectura disponible" }
        switch self {
        case .watts: return p.fastLoad == 1 ? "Potencia del sistema" : "Última lectura de macOS"
        case .input: return p.fastInput == 1 ? "Entrada desde la fuente" : "Última lectura de macOS"
        case .level: return "Carga restante"
        case .cpu: return "Promedio de todos los núcleos"
        case .memory: return "Uso aproximado de " + qty(p.totalGiB," GiB",0)
        case .flow: return "Positivo al cargar · negativo al descargar"
        case .cpuTemp: return p.cpuFromDie != 0 ? "Media del chip · TCMb" : "Media de sensores activos"
        case .hottest: return p.peakFromDie != 0 ? "Punto más caliente · TCMz" : "Máxima de sensores activos"
        case .gpuTemp: return "Media de sensores activos de la GPU"
        case .batteryTemp: return "Sensor del paquete de batería"
        }
    }
}

/* Values missing for a span create a gap in both the graph and the average. */
struct SeriesStats {
    var mean: Double = .nan
    var peak: Double = .nan
    var low: Double = .nan
    init(_ metric: Metric, _ data: [PulseSample], seconds: Double) {
        guard let last = data.last else { return }
        let start = last.timestamp - seconds
        var sum = 0.0, duration = 0.0
        var previous: PulseSample?
        for p in data {
            let v = metric.value(p)
            if p.timestamp >= start && v.isFinite {
                peak = peak.isFinite ? max(peak, v) : v
                low = low.isFinite ? min(low, v) : v
            }
            if let a = previous, a.timestamp < p.timestamp, p.timestamp > start {
                let old = metric.value(a)
                if old.isFinite && v.isFinite {
                    let span = p.timestamp - max(a.timestamp, start)
                    sum += old * span
                    duration += span
                }
            }
            previous = p
        }
        mean = duration > 0 ? sum / duration : metric.value(last)
    }
}

struct Pins {
    static let standard: [Metric] = [.watts, .cpu, .memory, .cpuTemp]
    private(set) var items: [Metric]
    init(saved: [String]?, legacyCompact: Bool) {
        var valid: [Metric] = []
        for key in saved ?? [] {
            if let metric = Metric(rawValue: key), !valid.contains(metric) { valid.append(metric) }
        }
        items = valid.isEmpty ? (legacyCompact ? [.watts] : Self.standard) : valid
    }
    mutating func toggle(_ m: Metric) {
        if items.contains(m) {
            if items.count > 1 { items.removeAll { $0 == m } }
        } else { items.append(m) }
    }
    mutating func only(_ m: Metric) { items = [m] }
    mutating func move(_ m: Metric, by n: Int) {
        guard let i = items.firstIndex(of:m), items.indices.contains(i+n) else { return }
        items.swapAt(i,i+n)
    }
    func visible(_ p: PulseSample) -> Pins {
        var copy = self
        copy.items = items.filter { $0.available(p) }
        if copy.items.isEmpty { copy.items = [.cpu] }
        return copy
    }
    func title(_ p: PulseSample) -> String {
        items.map { $0.status(p) }.joined(separator:"   ")
    }
}

final class Monitor: ObservableObject {
    @Published var reading: Reading?
    @Published var pins: Pins {
        didSet {
            UserDefaults.standard.set(pins.items.map(\.rawValue), forKey:"pins")
            changed?()
        }
    }
    @Published var seconds: Int {
        didSet {
            UserDefaults.standard.set(seconds,forKey:"seconds")
            updateSpeed?(seconds)
        }
    }
    @Published var minutes: Int {
        didSet { UserDefaults.standard.set(minutes, forKey:"minutes") }
    }
    @Published var section: SectionID = .mac {
        didSet { viewChanged?() }
    }
    @Published var settings = false {
        didSet { viewChanged?() }
    }
    var shift: ((Bool) -> Void)?
    var sync: (() -> Void)?
    var viewChanged: (() -> Void)?
    var changed: (() -> Void)?
    var updateSpeed: ((Int) -> Void)?
    var reset: (() -> Void)?
    init() {
        let d = UserDefaults.standard
        pins = Pins(saved:d.stringArray(forKey:"pins"), legacyCompact:d.bool(forKey:"compact"))
        let i = d.integer(forKey:"seconds")
        seconds = [2,5,10].contains(i) ? i : 2
        let m = d.integer(forKey:"minutes")
        minutes = [1,5,15].contains(m) ? m : 5
    }
}
