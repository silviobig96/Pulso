import AppKit
import SwiftUI

/* A single serial queue owns the sensor handles, CPU baselines and history.
   Sampling does not launch ioreg, powermetrics or any other process. */
private final class Sampler {
    private let queue = DispatchQueue(label:"local.pulsomac.meter", qos:.utility)
    private var timer: DispatchSourceTimer?
    private var series: [PulseSample] = []
    private var interval = 2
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
        source.schedule(deadline:.now(),repeating:.seconds(interval),leeway:.milliseconds(200))
        source.setEventHandler { [weak self] in self?.readOnce() }
        timer = source
        source.resume()
    }
    private func readOnce() {
        let p = pulseRead()
        let t = pulseTrack(p)
        if t.restarted != 0 { series.removeAll(keepingCapacity:true) }
        series.removeAll { p.timestamp - $0.timestamp > 900 }
        series.append(p)
        let reading = Reading(p:p,t:t,heat:heatName(),series:series)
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
            pulseClose()
            self.schedule()
        }
    }
    func stop() {
        queue.sync {
            timer?.cancel()
            timer = nil
            pulseClose()
        }
    }
}

@MainActor
private final class Delegate: NSObject, NSApplicationDelegate {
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
        let controller = NSHostingController(rootView: Panel(model:model))
        controller.sizingOptions = [.intrinsicContentSize, .preferredContentSize]
        popup.contentViewController = controller
        model.changed = { [weak self] in self?.update() }
        model.updateSpeed = { [weak self] n in self?.sampler.start(n) }
        model.reset = { [weak self] in self?.sampler.reset() }
        sampler.receive = { [weak self] reading in
            DispatchQueue.main.async {
                self?.model.reading = reading
                self?.update()
            }
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self,selector:#selector(sleepNow(_:)),name:NSWorkspace.willSleepNotification,object:nil)
        center.addObserver(self,selector:#selector(wakeNow(_:)),name:NSWorkspace.didWakeNotification,object:nil)
        sampler.start(model.seconds)
    }
    private func update() {
        guard let r = model.reading, let b = status?.button else { return }
        let title = model.pins.title(r.p)
        if lastTitle != title {
            renderBar(b,r.p,model.pins)
            lastTitle = title
        }
        b.toolTip = "Pulso · " + r.headline + "\nEntrada " + qty(r.p.inputW," W") +
            " · Límite " + r.limit + "\nBatería · " + batteryText(r.p.batteryW)
    }
    @objc private func toggle() {
        guard let b = status?.button else { return }
        if popup.isShown { popup.performClose(nil); return }
        NSApp.activate(ignoringOtherApps:true)
        if let view = popup.contentViewController?.view {
            popup.contentSize = view.fittingSize
        }
        popup.show(relativeTo:b.bounds,of:b,preferredEdge:.minY)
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
        if CommandLine.arguments.contains("--muestra") || CommandLine.arguments.contains("--terminal") {
            let watch = CommandLine.arguments.contains("--terminal")
            repeat {
                let p = pulseRead()
                print("Mac " + qty(p.loadW," W") + "   Entrada " + qty(p.inputW," W") +
                      "   Límite " + qty(p.limitW," W",0) + "   Batería " +
                      qty(p.percent,"%",0) + " · " + batteryText(p.batteryW))
                print("CPU " + qty(p.cpu,"%",0) + "   RAM " + qty(p.ramGiB," GiB") +
                      "   CPU " + qty(p.cpuC," °C",0) + "   Sistema " + heatName())
                print("CPU máx. " + qty(p.cpuHotC," °C") + "   GPU " + qty(p.gpuC," °C") +
                      "   Batería " + qty(p.batteryC," °C"))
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
