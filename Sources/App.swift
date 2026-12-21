import AppKit
import SwiftUI

/* A single serial queue owns the sensor handles, CPU baselines and history.
   Sampling does not launch ioreg, powermetrics or any other process. */
private final class Sampler {
    private let queue = DispatchQueue(label:"local.pulsomac.meter", qos:.utility)
    private var timer: DispatchSourceTimer?
    private var series: [PulseSample] = []
    private var interval = 2
    private let extras = Extensions()
    private var visible = false
    func show(_ section: SectionID?,open: Bool) {
        queue.async {
            self.visible = open
            self.extras.show(section)
            self.schedule()
        }
    }
    func shift(_ on: Bool?) {
        queue.async {
            if let on = on { self.extras.restart(on) }
            else { self.extras.syncStation() }
            self.schedule()
        }
    }
    private var sleeping = false
    var receive: ((Reading)->Void)?
    func start(_ seconds: Int) {
        queue.async {
            self.interval = seconds
            self.schedule()
        }
    }
    private func schedule() {
        timer?.cancel()
        timer = nil
        if sleeping { return }
        let source = DispatchSource.makeTimerSource(queue:queue)
        let delay = visible ? interval : max(5,interval)
        let first: DispatchTime = !visible && !series.isEmpty ? .now() + .seconds(delay) : .now()
        source.schedule(deadline:first,repeating:.seconds(delay),leeway:.milliseconds(visible ? 200 : 500))
        source.setEventHandler { [weak self] in autoreleasepool { self?.readOnce() } }
        timer = source
        source.resume()
    }
    private func readOnce() {
        let p = pulseRead()
        let t = pulseTrack(p)
        if t.restarted != 0 { series.removeAll(keepingCapacity:true) }
        series.removeAll { p.timestamp - $0.timestamp > 900 }
        series.append(p)
        if series.count > 600 { series.removeFirst(series.count-600) }
        let detail = extras.collect(p,t)
        let reading = Reading(p:p,t:t,heat:visible ? heatName() : "",series:visible ? series : [],
                              extra:visible ? detail : ExtendedReading(warning:detail.warning))
        receive?(reading)
    }
    func reset() {
        queue.async {
            pulseClear()
            if !self.sleeping { self.readOnce() }
        }
    }
    func pause(_ paused: Bool) {
        queue.async {
            self.sleeping = paused
            self.series.removeAll()
            self.extras.pause()
            pulseClose()
            self.schedule()
        }
    }
    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
            extras.pause()
            pulseClose()
        }
    }
}

@MainActor
private final class Delegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model = Monitor()
    private let sampler = Sampler()
    private let popup = NSPopover()
    private var lastTitle = ""
    private var status: NSStatusItem?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        status = item
        if let b = item.button {
            b.title = "— W"
            b.font = NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium)
            b.target = self
            b.action = #selector(toggle)
            b.setAccessibilityLabel("Pulso, monitor de consumo")
        }
        popup.behavior = .transient
        popup.animates = false
        popup.delegate = self
        model.viewChanged = { [weak self] in
            guard let self = self, self.popup.isShown else { return }
            self.sampler.show(self.model.settings ? nil : self.model.section,open:true)
        }
        model.shift = { [weak self] on in self?.sampler.shift(on) }
        model.sync = { [weak self] in self?.sampler.shift(nil) }
        model.changed = { [weak self] in
            guard let self = self, let reading = self.model.reading else { return }
            self.update(reading)
        }
        model.updateSpeed = { [weak self] n in self?.sampler.start(n) }
        model.reset = { [weak self] in self?.sampler.reset() }
        sampler.receive = { [weak self] reading in
            DispatchQueue.main.async {
                guard let self = self else { return }
                if self.popup.isShown && !reading.series.isEmpty { self.model.reading = reading }
                self.update(reading)
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(sleepNow(_:)),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(wakeNow(_:)),name:NSWorkspace.didWakeNotification,object:nil)
        sampler.start(model.seconds)
    }
    private func update(_ r: Reading) {
        guard let b = status?.button else { return }
        let indicator = r.extra.warning.isEmpty ? "" : "! "
        let visible = model.pins.visible(r.p)
        let title = indicator + visible.title(r.p)
        if lastTitle != title {
            renderBar(b,r.p,visible,indicator)
            lastTitle = title
        }
        let note = r.extra.warning.isEmpty ? "" : r.extra.warning + "\n"
        if r.p.hasBattery == 0 {
            b.toolTip = note + "Pulso · " + chipName(r.p.chip) + "\n" + title
            return
        }
        b.toolTip = note + "Pulso · " + r.headline + "\nEntrada " + qty(r.p.inputW," W") +
            " · Límite " + r.limit + "\nBatería · " + batteryText(r.p.batteryW)
    }
    @objc private func toggle() {
        guard let b = status?.button else { return }
        if popup.isShown { popup.performClose(nil); return }
        let controller = NSHostingController(rootView:Panel(model:model))
        controller.sizingOptions = [.intrinsicContentSize,.preferredContentSize]
        popup.contentViewController = controller
        NSApp.activate(ignoringOtherApps:true)
        if let view = popup.contentViewController?.view {
            popup.contentSize = view.fittingSize
        }
        popup.show(relativeTo:b.bounds,of:b,preferredEdge:.minY)
        sampler.show(model.settings ? nil : model.section,open:true)
    }
    func popoverDidClose(_ notification: Notification) {
        sampler.show(nil,open:false)
        popup.contentViewController = nil
        model.reading = nil
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popup.isShown { toggle() }
        return true
    }
    @objc private func sleepNow(_ notification: Notification) { sampler.pause(true) }
    @objc private func wakeNow(_ notification: Notification) { sampler.pause(false) }
    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        sampler.stop()
    }
}

@main
struct PulsoMain {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--pruebas") {
            verifyPresentation()
            return
        }
        if CommandLine.arguments.contains("--compatibilidad") {
            let first = pulseRead()
            _ = pulsoHardware(first.timestamp,1)
            Thread.sleep(forTimeInterval:2)
            let point = pulseRead()
            let hw = pulsoHardware(point.timestamp,1)
            print(compatibilityReport(point,hw,major:ProcessInfo.processInfo.operatingSystemVersion.majorVersion))
            pulsoHardwareReset()
            pulseClose()
            return
        }
        if CommandLine.arguments.contains("--diagnostico") {
            let withClocks = CommandLine.arguments.contains("--frecuencias")
            for i in 0..<2 {
                let point = pulseRead()
                let count = pulsoApps(point.timestamp)
                let hw = pulsoHardware(point.timestamp,withClocks ? 1 : 0)
                var metered = 0
                for index in 0..<count {
                    if pulsoProcess(index).watts > 0 { metered += 1 }
                }
                print("Procesos visibles \(count) · con energía positiva \(metered)")
                var info = [chipName(point.chip)]
                if hw.coresE > 0 { info.append("CPU E " + qty(hw.efficiency," %")) }
                if hw.coresP > 0 { info.append("CPU P " + qty(hw.performance," %")) }
                if hw.coresS > 0 { info.append("CPU S " + qty(hw.superUsage," %")) }
                if hw.gpu.isFinite { info.append("GPU " + qty(hw.gpu," %")) }
                if hw.fan0.isFinite { info.append("Ventilador " + qty(hw.fan0," rpm",0)) }
                print(info.joined(separator:" · "))
                if i == 1 && point.hasBattery != 0 {
                    print("Salud de batería estimada " + qty(hw.health," %",0) +
                          " · Ciclos " + qty(hw.cycles,"",0))
                }
                if withClocks {
                    print("Frecuencias E/P/GPU · " + qty(hw.mhzE," MHz",0) + " / " +
                          qty(hw.mhzP," MHz",0) + " / " + qty(hw.mhzGPU," MHz",0))
                    if i == 1 && !hw.mhzGPU.isFinite {
                        pulsoGPUClockDiagnostic()
                    }
                }
                if i == 0 { Thread.sleep(forTimeInterval:2) }
            }
            pulsoAppsReset()
            pulsoHardwareReset()
            pulseClose()
            return
        }
        if CommandLine.arguments.contains("--muestra") || CommandLine.arguments.contains("--terminal") {
            let watch = CommandLine.arguments.contains("--terminal")
            repeat {
                let p = pulseRead()
                var power = "Mac " + qty(p.loadW," W")
                if p.hasBattery != 0 {
                    power += "   Entrada " + qty(p.inputW," W") + "   Límite " + qty(p.limitW," W",0)
                    power += "   Batería " + qty(p.percent,"%",0) + " · " + batteryText(p.batteryW)
                }
                print(power)
                print("CPU " + qty(p.cpu,"%",0) + "   RAM " + qty(p.ramGiB," GiB") +
                      "   CPU " + qty(p.cpuC," °C",0) + "   Sistema " + heatName())
                print("CPU máx. " + qty(p.cpuHotC," °C") + "   GPU " + qty(p.gpuC," °C") +
                      (p.hasBattery != 0 ? "   Batería " + qty(p.batteryC," °C") : ""))
                if watch { Thread.sleep(forTimeInterval:2) }
            } while watch
            pulseClose()
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = Delegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
