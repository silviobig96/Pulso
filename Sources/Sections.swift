import AppKit
import SwiftUI

private struct Pair: View {
    let label: String, value: String
    init(_ label: String,_ value: String) { self.label = label; self.value = value }
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary).lineLimit(1)
            Spacer()
            Text(value).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
    }
}
private struct Hint: View {
    let label: String
    init(_ label: String) { self.label = label }
    var body: some View {
        Text(label).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
}
private struct AppGraph: View {
    let row: AppRow
    let order: Order
    var body: some View {
        Canvas { context,size in
            let points = row.samples
            let span = max(1.0,row.recorded(order))
            var peak = 0.1
            for p in points {
                let v = order.value(p)
                if v.isFinite { peak = max(peak,v) }
            }
            var line = Path(), grid = Path()
            for i in 1...3 {
                let y = size.height*CGFloat(i)/4
                grid.move(to:CGPoint(x:0,y:y))
                grid.addLine(to:CGPoint(x:size.width,y:y))
            }
            context.stroke(grid,with:.color(.secondary.opacity(0.25)),lineWidth:0.5)
            var prior: Double?
            for p in points {
                let v = order.value(p)
                guard v.isFinite else { prior = nil; continue }
                let x = 2 + max(0,size.width-4)*CGFloat(1-(row.current.time-p.time)/span)
                let y = (size.height-4)*CGFloat(1-v/peak)+2
                let point = CGPoint(x:x,y:y)
                if let old = prior, p.time-old < 26 { line.addLine(to:point) }
                else { line.move(to:point) }
                prior = p.time
                context.fill(Path(ellipseIn:CGRect(x:x-1.5,y:y-1.5,width:3,height:3)),with:.color(aqua))
            }
            context.stroke(line,with:.color(aqua),lineWidth:1.7)
        }.frame(height:62).padding(.horizontal,2)
    }
}

struct ApplicationsView: View {
    let rows: [AppRow]
    @State private var order = Order.cpu
    @State private var selected = ""
    @AppStorage("trackApps") private var tracking = false
    private var filtered: [AppRow] {
        rows.filter { app in
            if order == .awake { return app.awake }
            if order == .change { return app.rise.isFinite }
            return true
        }.sorted {
            let a = order.score($0), b = order.score($1)
            return a == b ? $0.id < $1.id : a > b
        }
    }
    var body: some View {
        let items = filtered
        let focus = items.first(where:{ $0.id == selected }) ?? items.first
        VStack(alignment:.leading,spacing:9) {
            Picker("Ordenar",selection:$order) {
                ForEach(Order.allCases) { o in Text(o.rawValue).tag(o) }
            }.labelsHidden().pickerStyle(.segmented).controlSize(.small)
             .onChange(of:order) { _ in selected = "" }
            if let row = focus {
                let duration = Int(row.recorded(order))
                VStack(alignment:.leading,spacing:5) {
                    HStack {
                        Text(row.id).font(.headline).lineLimit(1)
                        Spacer()
                        Text("\(row.processes) proc.").font(.caption).foregroundStyle(.secondary)
                        if duration > 0 {
                            Text(String(format:"%d:%02d",duration/60,duration%60))
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    HStack {
                        Text(qty(row.current.cpu," % CPU"))
                        Spacer()
                        Text(Order.memory.format(row.current.memory))
                        Spacer()
                        Text(qty(row.current.watts," W")).foregroundStyle(aqua)
                    }.monospacedDigit()
                    if duration > 0 && order.value(row.current).isFinite {
                        AppGraph(row:row,order:order)
                    } else { Hint("Sin suficientes muestras para la gráfica.").frame(height:62) }
                }.padding(11).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
                ScrollView {
                    LazyVStack(spacing:2) {
                        ForEach(items) { app in
                            Button { selected = app.id } label: {
                                HStack {
                                    if app.awake { Image(systemName:"moon.zzz").foregroundStyle(.orange).help("Solicita evitar el reposo") }
                                    Text(app.id).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(order.format(order == .change ? app.rise : order.value(app.current))).monospacedDigit()
                                }.padding(.horizontal,8).frame(height:27).contentShape(Rectangle())
                                .background(app.id == row.id ? aqua.opacity(0.15) : Color.clear,in:RoundedRectangle(cornerRadius:6))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            } else if order == .change {
                let elapsed = rows.reduce(0.0) { max($0,$1.recorded(.watts)) }
                VStack(alignment:.leading,spacing:8) {
                    Label("Comparación de consumo",systemImage:"clock").font(.headline)
                    ProgressView(value:min(300.0,elapsed),total:300.0).tint(aqua)
                    if elapsed >= 280 {
                        Hint("Aún no hay dos lecturas de potencia comparables para la misma app.")
                    } else {
                        Hint("Se necesitan unos cinco minutos de lecturas por app. Mantén Apps abierto o activa el seguimiento para continuar con el panel cerrado.")
                    }
                }.padding(12).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
                Spacer()
            } else {
                Hint(order == .awake ? "No se detectaron solicitudes de vigilia en tu cuenta." : "Obteniendo procesos de tu cuenta…")
                Spacer()
            }
            if order == .change {
                if !items.isEmpty { Hint("Cambio en unos cinco minutos. La curva muestra los watts atribuidos a la app.") }
            }
            else if order == .awake { Hint("Solicitudes para mantener activa la Mac o la pantalla. Se ordenan por CPU.") }
            else { Hint("CPU sobre el total de núcleos. Los watts atribuidos son parciales y pueden faltar. La gráfica sigue la métrica elegida.") }
            Toggle("Medir cada 15–20 s con el panel cerrado",isOn:$tracking).toggleStyle(.checkbox).font(.caption)
        }
    }
}
struct DeviceView: View {
    let h: PulseHardware
    let point: PulseSample
    @State private var copyResult = ""
    @AppStorage("clocks") private var clocks = false
    private var pressure: String {
        switch h.pressure { case 1: return "Normal"; case 2: return "Elevada"; case 4: return "Crítica"; default: return "—" }
    }
    private func chip(_ pct: Double,_ freq: Double) -> String {
        qty(pct," %") + (clocks && freq.isFinite ? "  ·  " + qty(freq," MHz",0) : "")
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:8) {
                Group {
                    Text(chipName(h.chip)).font(.headline)
                    if h.coresE > 0 { Pair("Eficiencia · \(h.coresE)",chip(h.efficiency,h.mhzE)) }
                    if h.coresP > 0 { Pair("Rendimiento · \(h.coresP)",chip(h.performance,h.mhzP)) }
                    if h.coresS > 0 { Pair("Super · \(h.coresS)",qty(h.superUsage," %")) }
                    if h.gpu.isFinite { Pair("GPU global",chip(h.gpu,h.mhzGPU)) }
                    Toggle("Frecuencias estimadas · experimental",isOn:$clocks).toggleStyle(.checkbox).font(.caption)
                    if clocks { Hint("Media en estados activos. Solo se muestran los MHz con datos suficientes.") }
                    Divider()
                }
                Group {
                    let fans = [h.fan0,h.fan1].filter { $0.isFinite }.map { qty($0," rpm",0) }
                    if !fans.isEmpty { Pair(fans.count == 1 ? "Ventilador" : "Ventiladores",fans.joined(separator:"  ·  ")) }
                    Pair("Presión de memoria",pressure)
                    Pair("Comprimida · swap",qty(h.compressed," GiB") + "  ·  " + qty(h.swap," GiB"))
                    Pair("Disco · lectura / escritura",qty(h.diskRead,"") + " / " + qty(h.diskWrite," MB/s"))
                    Pair("Red · bajada / subida",qty(h.down,"") + " / " + qty(h.up," MB/s"))
                    if h.health.isFinite {
                        Pair("Batería · salud aprox.",qty(h.health," %",0) + (h.cycles.isFinite ? "  ·  " + qty(h.cycles," ciclos",0) : ""))
                    } else if h.cycles.isFinite {
                        Pair("Ciclos de batería",qty(h.cycles,"",0))
                    }
                    Divider()
                }
                Text("Pulso con este panel abierto").font(.headline)
                Pair("CPU · memoria física",qty(h.ownCPU," %") + "  ·  " + qty(h.ownMiB," MiB"))
                Hint("100 % de CPU equivale aquí a un núcleo. Las tasas necesitan dos lecturas. La actividad por grupo de núcleos es aproximada.")
                Divider()
                HStack {
                    Button("Copiar diagnóstico de compatibilidad") {
                        let text = compatibilityReport(point,h,major:ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
                        let clipboard = NSPasteboard.general
                        clipboard.clearContents()
                        copyResult = clipboard.setString(text,forType:.string) ? "Copiado" : "Error al copiar"
                    }.controlSize(.small)
                    Text(copyResult).font(.caption).foregroundStyle(.secondary)
                }
                Hint("Incluye chip, versión principal de macOS, grupos de CPU y sensores con lectura. Se copia localmente y tú decides si lo compartes.")
            }
        }
    }
}

struct ShiftView: View {
    let extra: ExtendedReading
    let model: Monitor
    @AppStorage("capacityWh") private var capacity = 1024.0
    @AppStorage("workHours") private var hours = 8.0
    @AppStorage("stationPct") private var remaining = 100.0
    @AppStorage("efficiencyPct") private var efficiency = 90.0
    @AppStorage("extraWatts") private var others = 0.0
    @AppStorage("powerAlerts") private var alerts = false
    @AppStorage("budget") private var budget = 0.0
    private func control(_ title: String,_ number: Binding<Double>,_ range: ClosedRange<Double>,_ unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField(title,value:number,format:.number.grouping(.never)).labelsHidden()
                .multilineTextAlignment(.trailing).frame(width:72)
                .onChange(of:number.wrappedValue) { v in
                    if !range.contains(v) { number.wrappedValue = min(range.upperBound,max(v,range.lowerBound)) }
                }
            Text(unit).foregroundStyle(.secondary).frame(width:34,alignment:.leading)
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:8) {
                if let p = extra.plan {
                    VStack(alignment:.leading,spacing:6) {
                        Text("Autonomía estimada").font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Text(qty(p.hours," h")).font(.system(size:28,weight:.semibold,design:.rounded))
                            Spacer()
                            if p.hours.isFinite {
                                Text(p.finishWh == 0 ? "Meta cumplida" : (p.remaining >= p.finishWh ? "Cubriría la jornada" : "Reserva insuficiente"))
                                    .font(.callout.weight(.medium)).foregroundStyle(p.remaining >= p.finishWh ? aqua : amber)
                            }
                        }
                        Pair("Energía disponible",qty(p.remaining," Wh",0))
                        Pair("Para terminar la jornada",qty(p.finishWh," Wh",0))
                        Pair("Consumo total estimado",qty(p.demand," W"))
                        Pair("Mac · " + qty(p.measured/3600," h") + " activas",qty(p.wh," Wh") + "  ·  " + qty(p.measured > 0 ? 3600*p.wh/p.measured : .nan," W"))
                    }.padding(11).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
                }
                VStack(alignment:.leading,spacing:4) {
                    Text("Fuente de energía").font(.headline)
                    Hint("Ingresa la capacidad y la carga de tu batería externa, estación portátil o UPS para estimar la autonomía.")
                }
                Group {
                    control("Capacidad", $capacity,1...50000,"Wh").disabled(extra.active)
                    control("Carga actual",$remaining,0...100,"%")
                    control("Eficiencia estimada",$efficiency,10...100,"%").disabled(extra.active)
                    control("Otros equipos",$others,0...5000,"W").disabled(extra.active)
                    control("Duración de la jornada",$hours,1...24,"h").disabled(extra.active)
                }
                HStack {
                    Button(extra.active ? "Terminar y reiniciar" : "Iniciar jornada") { model.shift?(!extra.active) }
                    if extra.active { Button("Actualizar carga") { model.sync?() } }
                }
                Hint("La estimación usa el consumo reciente y los datos que ingreses. Actualiza la carga después del reposo o de una recarga. Al salir de Pulso se reinicia la jornada.")
                Divider()
                Toggle("Avisos en la barra de menús",isOn:$alerts).toggleStyle(.checkbox)
                if alerts {
                    control("Presupuesto de la Mac",$budget,0...500,"W")
                    Hint("0 desactiva el presupuesto. También se avisa por poco margen, descarga sostenida, reserva insuficiente o aumentos de 5 W por app con seguimiento.")
                }
                if !extra.warning.isEmpty { Text(extra.warning).foregroundStyle(amber).font(.caption) }
            }
        }
    }
}

struct HistoryView: View {
    let data: HistoryData?
    @State private var period = 7
    @State private var message = ""
    @AppStorage("historyEnabled") private var enabled = false
    @AppStorage("trackApps") private var tracking = false
    @AppStorage("historyApps") private var names = false
    private func export(_ snapshot: HistoryData) {
        do {
            let dir = try FileManager.default.url(for:.downloadsDirectory,in:.userDomainMask,appropriateFor:nil,create:false)
            let file = dir.appendingPathComponent("Pulso-" + String(UUID().uuidString.prefix(8)) + ".csv")
            try Data(snapshot.csv.utf8).write(to:file,options:.withoutOverwriting)
            message = "Guardado en Descargas · " + file.lastPathComponent
            NSWorkspace.shared.activateFileViewerSelecting([file])
        } catch { message = error.localizedDescription }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            Toggle("Guardar resúmenes diarios en esta Mac",isOn:$enabled).toggleStyle(.checkbox)
            Hint("Consulta el consumo de los últimos 90 días. Si desactivas el historial, conservarás los resúmenes guardados.")
            if enabled {
                Toggle("Incluir nombres y energía de apps",isOn:$names).disabled(!tracking).toggleStyle(.checkbox)
                if !tracking { Hint("Para registrar nombres, activa también el seguimiento en Apps.") }
                if let source = data {
                    let current = source.total(period)
                    let before = source.total(period,previous:true)
                    Picker("Periodo",selection:$period) {
                        Text("Hoy").tag(1)
                        Text("7 días").tag(7)
                        Text("30 días").tag(30)
                    }.labelsHidden().pickerStyle(.segmented)
                    if !source.error.isEmpty { Text(source.error).foregroundStyle(amber) }
                    Pair("Energía · " + qty(current.seconds/3600," h"),qty(current.wh," Wh"))
                    Pair("Periodo anterior",before.seconds > 0 ? qty(before.wh," Wh") : "—")
                    Pair("Media · pico",qty(current.mean," W") + "  ·  " + (current.seconds > 0 ? qty(current.peak," W") : "—"))
                    Pair("CPU · media / máxima",qty(current.temperature," °C") + " / " + (current.hot > 0 ? qty(current.hot," °C") : "—"))
                    Divider()
                    ScrollView {
                        VStack(alignment:.leading,spacing:7) {
                            let top = source.top(period)
                            if !top.isEmpty {
                                Text("Apps · energía atribuida").font(.headline)
                                ForEach(top.indices,id:\.self) { i in Pair(top[i].key,qty(top[i].value," Wh")) }
                                Divider()
                            }
                            ForEach(source.days.filter { $0.day > source.today-period },id:\.day) { d in
                                Pair(d.date,qty(d.wh," Wh") + "  ·  " + qty(d.mean," W"))
                            }
                        }
                    }
                    Button("Exportar historial completo a CSV") { export(source) }.disabled(source.days.isEmpty)
                    if !message.isEmpty { Hint(message) }
                } else { ProgressView("Preparando historial…") }
            } else { Hint("Puedes ver las gráficas recientes sin activar el historial.") }
        }
    }
}
