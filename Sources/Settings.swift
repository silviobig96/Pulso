import AppKit
import SwiftUI
import ServiceManagement

struct SettingsPanel: View {
    @ObservedObject var model: Monitor
    @State private var login = SMAppService.mainApp.status
    @State private var problem = ""

    private var pinOrder: [Metric] {
        let selected = model.pins.items
        let order = selected + Metric.allCases.filter { !selected.contains($0) }
        guard let r = model.reading else { return order }
        return order.filter { r.supports($0) }
    }
    private var shownPins: [Metric] {
        pinOrder.filter { model.pins.items.contains($0) }
    }
    private func moveVisible(_ m: Metric,by step: Int) {
        let shown = shownPins
        let saved = model.pins.items
        guard let i = shown.firstIndex(of:m), shown.indices.contains(i+step),
              let oldIndex = saved.firstIndex(of:m), let newIndex = saved.firstIndex(of:shown[i+step]) else { return }
        model.pins.move(m,by:newIndex-oldIndex)
    }
    private func changeLogin(_ value: Bool) {
        problem = ""
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = error.localizedDescription
        }
        login = SMAppService.mainApp.status
    }
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("Barra de menús").font(.headline)
                Spacer()
                Button("Restablecer") { model.pins = Pins(saved:nil,legacyCompact:false) }
                    .controlSize(.small)
            }
            ScrollView(.horizontal,showsIndicators:false) {
                Text(model.reading.map { model.pins.visible($0.p).title($0.p) } ?? "—")
                    .monospacedDigit().font(.system(size:12,weight:.medium))
                    .padding(.horizontal,10).padding(.vertical,7)
            }.frame(height:30).background(.quaternary,in:RoundedRectangle(cornerRadius:8))
            Text("Marca las que quieras combinar. «Solo» deja una única métrica.")
                .font(.caption).foregroundStyle(.secondary)
            ScrollView {
                VStack(spacing:1) {
                    ForEach(pinOrder) { m in row(m) }
                }
            }
            Divider()
            HStack {
                Toggle("Abrir al iniciar sesión",isOn:Binding(
                    get: { login == .enabled || login == .requiresApproval },
                    set: { changeLogin($0) }
                )).toggleStyle(.checkbox)
                Spacer()
                if login == .requiresApproval {
                    Button("Autorizar en Ajustes") { SMAppService.openSystemSettingsLoginItems() }
                        .controlSize(.small)
                }
            }
            if !problem.isEmpty {
                Text(problem).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
            Text("Pulso 2.2  ·  Solo local  ·  Panel cerrado cada 5 s como mínimo").font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { login = SMAppService.mainApp.status }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
            login = SMAppService.mainApp.status
        }
    }
    private func row(_ m: Metric) -> some View {
        let selected = model.pins.items.contains(m)
        let single = model.pins.items.count == 1 && selected
        return HStack(spacing:7) {
            Toggle("",isOn:Binding(get:{ model.pins.items.contains(m) },set:{ _ in model.pins.toggle(m) }))
                .labelsHidden().toggleStyle(.checkbox).disabled(single)
                .accessibilityLabel(Text(m.name))
            Image(systemName:m.symbol).foregroundStyle(m.tint).frame(width:19)
            Text(m.name).lineLimit(1)
            Spacer()
            if selected {
                Button { moveVisible(m,by:-1) } label: { Image(systemName:"chevron.up") }
                    .disabled(shownPins.first == m).help("Mover a la izquierda")
                Button { moveVisible(m,by:1) } label: { Image(systemName:"chevron.down") }
                    .disabled(shownPins.last == m).help("Mover a la derecha")
            }
            Button("Solo") { model.pins.only(m) }.disabled(single)
        }.controlSize(.small).padding(.horizontal,7).frame(height:29)
         .background(selected ? m.tint.opacity(0.08) : Color.clear,in:RoundedRectangle(cornerRadius:7))
    }
}
