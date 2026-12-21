import Foundation

// A fixed vocabulary keeps raw system identifiers out of the shareable text.
func chipName(_ id: Int32) -> String {
    if id == 181 { return "Apple A18 Pro" }
    let suffix = ["", " Pro", " Max", " Ultra"]
    guard (10...63).contains(id), id % 10 < 4 else { return "Apple Silicon" }
    return "Apple M\(id / 10)" + suffix[Int(id % 10)]
}

extension Metric {
    func available(_ p: PulseSample) -> Bool {
        switch self {
        case .cpu, .memory: return true
        case .input: return p.hasBattery != 0 && (p.external == 0 || p.inputW.isFinite)
        case .level, .batteryTemp, .flow: return p.hasBattery != 0 && value(p).isFinite
        default: return value(p).isFinite
        }
    }
}

extension Reading {
    func supports(_ metric: Metric) -> Bool {
        if metric.available(p) { return true }
        // A short sensor dropout should leave a visible gap in the graph.
        return series.reversed().contains { metric.available($0) }
    }
}

func compatibilityReport(_ p: PulseSample, _ h: PulseHardware, major: Int) -> String {
    func flag(_ value: Bool) -> String { value ? "sí" : "sin lectura" }
    let groupCount = h.coresE + h.coresP + h.coresS
    let mapping = groupCount == 0 ? "sin datos" : (h.verified != 0 ? "verificado" : "aproximado")
    let fans = [h.fan0,h.fan1].filter { $0.isFinite }.count
    let rows = [
        "Pulso 2.2.0 · \(chipName(p.chip)) · macOS \(major)",
        "Núcleos E/P/S · \(h.coresE)/\(h.coresP)/\(h.coresS) · mapa \(mapping)",
        "Uso CPU \(flag(p.cpu.isFinite)) · GPU \(flag(h.gpu.isFinite)) · memoria \(flag(p.ramGiB.isFinite))",
        "Potencia \(flag(p.loadW.isFinite)) · batería \(flag(p.hasBattery != 0)) · ventiladores con lectura \(fans)",
        "Temperaturas · CPU \(flag(p.cpuC.isFinite)) · máxima \(flag(p.cpuHotC.isFinite))",
        "GPU \(flag(p.gpuC.isFinite)) · batería \(flag(p.hasBattery != 0 && p.batteryC.isFinite))",
        "MHz · E \(flag(h.mhzE.isFinite)) · P \(flag(h.mhzP.isFinite)) · GPU \(flag(h.mhzGPU.isFinite))"
    ]
    return rows.joined(separator:"\n")
}
