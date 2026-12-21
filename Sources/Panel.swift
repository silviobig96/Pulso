import SwiftUI
import AppKit

private enum Page: String, CaseIterable, Identifiable {
    case power = "Energía", tools = "Recursos", sensors = "Temperaturas"
    var id: String { rawValue }
    var metrics: [Metric] {
        switch self {
        case .power: return [.watts,.input,.flow,.level]
        case .tools: return [.cpu,.memory]
        case .sensors: return [.cpuTemp,.hottest,.gpuTemp,.batteryTemp]
        }
    }
}

struct Panel: View {
    @ObservedObject var model: Monitor
    @State private var page: Page = .power
    @State private var focus: Metric = .watts
    private var span: Double { Double(model.minutes)*60 }
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:7) {
                Image(systemName:"waveform.path.ecg").foregroundStyle(aqua)
                Text("Pulso").font(.system(size:16,weight:.semibold))
                Spacer()
                if let r = model.reading {
                    if ProcessInfo.processInfo.isLowPowerModeEnabled {
                        Image(systemName:"leaf.fill").foregroundStyle(.green).help("Ahorro de energía")
                    }
                    if r.p.hasBattery != 0 && r.p.percent.isFinite {
                        Image(systemName:r.p.external == 1 ? "bolt.fill" : "battery.75")
                        Text(r.battery).monospacedDigit()
                    }
                }
                Button { model.settings.toggle() } label: {
                    Image(systemName:model.settings ? "checkmark.circle.fill" : "gearshape").font(.system(size:16))
                }.buttonStyle(.plain).help(model.settings ? "Listo" : "Configurar la barra de menús")
            }
            if model.settings {
                SettingsPanel(model:model)
            } else if let r = model.reading {
                Picker("Sección",selection:$model.section) {
                    ForEach(SectionID.allCases) { item in Text(item.rawValue).tag(item) }
                }.labelsHidden().pickerStyle(.segmented)
                switch model.section {
                case .apps: ApplicationsView(rows:r.extra.apps)
                case .device:
                    if let h = r.extra.hardware { DeviceView(h:h,point:r.p) }
                    else { ProgressView("Midiendo el equipo…") }
                case .shift: ShiftView(extra:r.extra,model:model)
                case .history: HistoryView(data:r.extra.history)
                case .mac: mainPanel(r)
                }
            } else {
                ProgressView("Leyendo sensores…").frame(maxWidth:.infinity)
            }
            Spacer(minLength:0)
            Divider()
            HStack(spacing:8) {
                Text("Actualizar").font(.caption).foregroundStyle(.secondary)
                Picker("Intervalo",selection:$model.seconds) {
                    ForEach([2,5,10],id:\.self) { n in Text("\(n) s").tag(n) }
                }.labelsHidden().frame(width:66)
                Spacer()
                if model.settings {
                    Button("Listo") { model.settings = false }.keyboardShortcut(.defaultAction)
                } else {
                    if model.section == .mac {
                        Button { model.reset?() } label: { Image(systemName:"arrow.counterclockwise") }
                            .help("Reiniciar gráficos y balance")
                    }
                    Button("Ajustes") { model.settings = true }.keyboardShortcut(",",modifiers:.command)
                }
                Button("Salir") { NSApp.terminate(nil) }.keyboardShortcut("q",modifiers:.command)
            }.controlSize(.small)
        }.padding(17).frame(width:424,height:634,alignment:.topLeading)
    }
    @ViewBuilder private func mainPanel(_ r: Reading) -> some View {
        Picker("Métricas",selection:$page) {
            ForEach(Page.allCases) { item in Text(item.rawValue).tag(item) }
        }.labelsHidden().pickerStyle(.segmented)
         .onChange(of:page) { page in focus = page.metrics[0] }
        let metrics = page.metrics.filter { r.supports($0) }
        if let current = metrics.first(where: { $0 == focus }) ?? metrics.first {
            DetailGraph(r:r,metric:current,minutes:model.minutes).id(current)
            HStack {
                Text("Historial").foregroundStyle(.secondary).font(.caption)
                Spacer()
                Picker("Periodo",selection:$model.minutes) {
                    ForEach([1,5,15],id:\.self) { m in Text("\(m) min").tag(m) }
                }.controlSize(.small).pickerStyle(.segmented).labelsHidden().frame(width:204)
            }
            VStack(spacing:3) {
                ForEach(metrics) { m in metricRow(m,r,on:m == current) }
            }
        } else {
            Text(page == .power ? "Sin lecturas de energía. En Recursos puedes consultar CPU y memoria." :
                 "Este equipo aún no ofrece lecturas de temperatura.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
        Divider()
        switch page {
        case .power:
            if r.p.hasBattery != 0 { powerSummary(r) }
            else if r.p.loadW.isFinite { Text("Potencia del sistema · sin datos de batería").font(.caption).foregroundStyle(.secondary) }
        case .tools: resources(r)
        case .sensors: temperatures(r)
        }
    }
    private func metricRow(_ m: Metric,_ r: Reading,on: Bool) -> some View {
        return Button { focus = m } label: {
            HStack(spacing:7) {
                Image(systemName:m.symbol).foregroundStyle(m.tint).frame(width:18)
                Text(m.name).fontWeight(on ? .medium : .regular).lineLimit(1).minimumScaleFactor(0.83)
                Spacer(minLength:2)
                Trace(r:r,metric:m,span:span,mini:true).frame(width:78,height:21)
                Text(m.format(m.value(r.p))).monospacedDigit().frame(width:86,alignment:.trailing)
            }.padding(.horizontal,8).frame(height:34).contentShape(Rectangle())
             .background(on ? m.tint.opacity(0.13) : Color.clear,in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).help("Ver gráfica · " + m.note(r.p))
    }
    private func powerSummary(_ r: Reading) -> some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(spacing:6) {
                Circle().fill(r.accent).frame(width:8,height:8)
                Text(r.headline).fontWeight(.semibold)
                Spacer()
                Text(String(format:"%d:%02d",Int(r.t.elapsed)/60,Int(r.t.elapsed)%60))
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(r.explanation).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            HStack {
                Text("Batería · " + batteryText(r.p.batteryW))
                Spacer()
                Text("Límite " + r.limit)
            }.font(.caption).monospacedDigit()
            if !r.fast { Text("Alguna lectura es lenta o no está disponible.").font(.caption2).foregroundStyle(.secondary) }
        }
    }
    private func resources(_ r: Reading) -> some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("Memoria unificada").fontWeight(.semibold)
                Spacer()
                Text(qty(r.p.totalGiB," GiB",0)).monospacedDigit()
            }
            if r.p.ramGiB.isFinite && r.p.totalGiB > 0 {
                ProgressView(value:r.p.ramGiB,total:r.p.totalGiB).tint(.purple)
                Text(qty(100*r.p.ramGiB/r.p.totalGiB," %",0) + " en uso · estimación de memoria física")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("El porcentaje de CPU combina todos los núcleos. Selecciona una fila para ampliar su gráfica.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func temperatures(_ r: Reading) -> some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Text("Estado térmico de macOS").fontWeight(.semibold)
                Spacer()
                Text(r.heat)
            }
            Text("Las lecturas inactivas se omiten. Si no queda un sensor válido, se muestra una raya.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
