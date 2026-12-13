import AppKit
import Combine
import SwiftUI

/// Reines AppKit-Gerüst: Statusleisten-Icon, Popover mit der SwiftUI-Ansicht, Kontextmenü.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let monitor = Monitor()
    private let state = PanelState()
    /// Überlebt das Schließen: Panel-Höhe vom letzten Öffnen → richtige ScrollView-Entscheidung ab dem ersten Bild.
    private let layout = LayoutBox(inWindow: true)
    private let popover = NSPopover()
    private var statusItem: NSStatusItem!
    private var cancellables = Set<AnyCancellable>()
    /// Balkenstufen des zuletzt gezeichneten Icons.
    private var lastIconKey: [Int]?
    /// Geglättete CPU-Last fürs Icon (das Panel zeigt weiter die exakten Werte).
    private var iconCPU: Double?
    /// Geglättete Icon-Werte (CPU, Speicher, Laufwerk) für Neuzeichnen ohne neue Messung.
    private var iconValues: [Double] = [0, 0, 0]
    /// Ruhezustand nachlesen, falls er im Terminal umgeschaltet wurde (ein pmset-Aufruf pro Minute).
    private var sleepTimer: Timer?
    private var escapeMonitor: Any?
    /// Transientes Popover schließt schon beim mouseDown auf das Icon – das folgende mouseUp darf es nicht wieder öffnen.
    private var lastClose = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        state.launchAtLogin = LoginItem.isEnabled
        wirePanelState()
        setupStatusItem()
        setupPopover()
        observeWorkspace()
        monitor.start()
        refreshSleepState()
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshSleepState() }
        }
        sleepTimer?.tolerance = 10
    }

    // MARK: - Statusleiste

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.image = StatusIconRenderer.image(cpu: 0, memory: 0, disk: 0)
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        monitor.$snapshot
            .sink { [weak self] snapshot in self?.updateIcon(snapshot) }
            .store(in: &cancellables)
    }

    private func updateIcon(_ s: Snapshot) {
        let disk = (s.disks.first(where: \.isBoot) ?? s.disks.first)?.usedFraction ?? 0
        // Jedes Icon-Update kostet ~20 ms (macOS spiegelt das Status-Item), ein Vielfaches der Messung.
        // Daher CPU fürs Icon glätten (Zeitkonstante 6 s) und nur bei sichtbarer Änderung zeichnen:
        // 20 Stufen ≈ 1 pt Balkenlänge.
        let smoothing = 1 - exp(-monitor.interval / 6)
        let cpu = iconCPU.map { $0 + (s.cpu.usage - $0) * smoothing } ?? s.cpu.usage
        iconCPU = cpu
        iconValues = [cpu, s.memory.fraction, disk]
        drawIconIfNeeded()
    }

    /// Zeichnet nur, wenn sich ein Balken sichtbar oder der Ruhezustand (Tooltip) geändert hat.
    /// Das Icon selbst bleibt immer gleich breit – sonst rutschen alle anderen Menüleisten-Icons.
    private func drawIconIfNeeded() {
        let values = iconValues
        let sleepOff = state.sleepDisabled == true
        let key = values.map { Int(($0 * 20).rounded()) } + [sleepOff ? 1 : 0]
        guard key != lastIconKey, let button = statusItem.button else { return }
        lastIconKey = key
        button.image = StatusIconRenderer.image(cpu: values[0], memory: values[1], disk: values[2])
        let percents = values.map { Int(($0 * 100).rounded()) }
        var text = tr("CPU \(percents[0]) %, Speicher \(percents[1]) %, Festplatte \(percents[2]) %",
                      "CPU \(percents[0]) %, memory \(percents[1]) %, disk \(percents[2]) %")
        if sleepOff {
            text += tr(" · Ruhezustand aus – läuft zugeklappt weiter", " · Sleep off – keeps running when closed")
        }
        button.toolTip = text
        button.setAccessibilityLabel("Pegli – \(text)")
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRight = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if isRight {
            showContextMenu()
        } else {
            togglePopover()
        }
    }

    private func showContextMenu() {
        if popover.isShown { popover.performClose(nil) }
        let menu = NSMenu()
        let awake = NSMenuItem(title: tr("Zugeklappt wach bleiben", "Stay Awake When Closed"), action: #selector(toggleSleepDisabled), keyEquivalent: "")
        awake.target = self
        awake.state = state.sleepDisabled == true ? .on : .off
        menu.addItem(awake)
        menu.addItem(.separator())
        let login = NSMenuItem(title: tr("Beim Anmelden starten", "Launch at Login"), action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self
        login.state = LoginItem.isEnabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: tr("Pegli beenden", "Quit Pegli"), action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        // Menü nur für diesen Klick anhängen, sonst öffnet auch Linksklick das Menü.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggleSleepDisabled() {
        guard let current = state.sleepDisabled else { return }
        setSleepDisabled(!current)
    }

        @objc private func toggleLaunchAtLogin() {
        state.onSetLaunchAtLogin(!LoginItem.isEnabled)
    }

    @objc private func quit() {
        state.onQuit()
    }

    // MARK: - Popover

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self
    }

    private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else if Date().timeIntervalSince(lastClose) > 0.3 {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        // Hosting-Controller nur solange offen → geschlossen kein SwiftUI-Update je Tick.
        let hosting = NSHostingController(rootView: PopoverView(monitor: monitor, state: state, layout: layout))
        hosting.sizingOptions = .preferredContentSize
        popover.contentViewController = hosting
        popover.contentSize = hosting.view.fittingSize
        popover.behavior = state.isPinned ? .applicationDefined : .transient
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func closePopover() {
        if popover.isShown { popover.performClose(nil) }
    }

    func popoverWillShow(_ notification: Notification) {
        monitor.detailed = true
        refreshSleepState()
        installEscapeMonitor()
    }

    func popoverDidClose(_ notification: Notification) {
        monitor.detailed = false
        lastClose = Date()
        removeEscapeMonitor()
        popover.contentViewController = nil
    }

    /// Escape schließt das Panel – auch wenn angepinnt.
    private func installEscapeMonitor() {
        removeEscapeMonitor()
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { self?.closePopover() }
            return nil
        }
    }

    private func removeEscapeMonitor() {
        if let m = escapeMonitor { NSEvent.removeMonitor(m) }
        escapeMonitor = nil
    }

    // MARK: - PanelState-Aktionen

    private func wirePanelState() {
        state.onTogglePin = { [weak self] in
            guard let self else { return }
            state.isPinned.toggle()
            popover.behavior = state.isPinned ? .applicationDefined : .transient
        }
        state.onClose = { [weak self] in self?.closePopover() }
        state.onQuit = { NSApp.terminate(nil) }
        state.onSetLaunchAtLogin = { [weak self] enabled in
            do {
                if enabled { try LoginItem.enable() } else { try LoginItem.disable() }
            } catch {
                NSLog("Pegli: Autostart konnte nicht geändert werden: \(error.localizedDescription)")
            }
            self?.state.launchAtLogin = LoginItem.isEnabled
        }
        state.onOpenExternal = { [weak self] section in
            self?.openExternal(section)
        }
        state.onSetSleepDisabled = { [weak self] disabled in
            self?.setSleepDisabled(disabled)
        }
    }

    // MARK: - Ruhezustand

    /// Liest `pmset -g` im Hintergrund und übernimmt das Ergebnis (Panel + Menüleiste).
    private func refreshSleepState() {
        DispatchQueue.global(qos: .utility).async {
            let value = SleepSetting.read()
            DispatchQueue.main.async { [weak self] in self?.applySleepState(value) }
        }
    }

    private func applySleepState(_ value: Bool?) {
        if state.sleepDisabled != value { state.sleepDisabled = value }
        drawIconIfNeeded()
    }

    /// Umschalten mit Admin-Rechten (sudoers-Regel oder Passwortdialog), danach immer neu lesen.
    private func setSleepDisabled(_ disabled: Bool) {
        guard !state.sleepBusy else { return }
        state.sleepBusy = true
        state.sleepError = nil
        // Panel offen halten, während der Passwortdialog den Fokus hat – so sieht man den Schalter umspringen.
        popover.behavior = .applicationDefined
        let prompt = disabled
            ? tr("Pegli möchte den Ruhezustand ausschalten (Mac läuft zugeklappt weiter).",
                 "Pegli wants to turn off system sleep (Mac keeps running when closed).")
            : tr("Pegli möchte den Ruhezustand wieder einschalten.", "Pegli wants to turn system sleep back on.")
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = SleepSetting.apply(sleepDisabled: disabled, prompt: prompt)
            let value = SleepSetting.read()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                state.sleepBusy = false
                popover.behavior = state.isPinned ? .applicationDefined : .transient
                if case .failed(let message) = outcome {
                    NSLog("Pegli: Ruhezustand ließ sich nicht umschalten: \(message)")
                    state.sleepError = tr("Umschalten fehlgeschlagen.", "Couldn’t change the setting.")
                }
                applySleepState(value)
            }
        }
    }

    private func openExternal(_ section: PanelSection) {
        switch section {
        case .cpu, .memory, .network, .thermal:
            openApp("com.apple.ActivityMonitor")
        case .disk:
            openApp("com.apple.DiskUtility")
        case .battery:
            if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                NSWorkspace.shared.open(url)
            }
        }
        if !state.isPinned { closePopover() }
    }

    private func openApp(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            NSLog("Pegli: App \(bundleID) nicht gefunden")
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, error in
            if let error { NSLog("Pegli: \(bundleID) ließ sich nicht öffnen: \(error.localizedDescription)") }
        }
    }

    // MARK: - System-Ereignisse

    private func observeWorkspace() {
        let nc = NSWorkspace.shared.notificationCenter
        Publishers.Merge(
            nc.publisher(for: NSWorkspace.didMountNotification),
            nc.publisher(for: NSWorkspace.didUnmountNotification)
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] _ in self?.monitor.refreshDisks() }
        .store(in: &cancellables)

        // Nach dem Aufwachen Timer neu aufsetzen (Dispatch-Timer laufen nach Sleep versetzt).
        nc.publisher(for: NSWorkspace.didWakeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.monitor.start()
                self?.refreshSleepState()
            }
            .store(in: &cancellables)
    }
}
