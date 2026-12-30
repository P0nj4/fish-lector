import AppKit
import ApplicationServices
import ServiceManagement
// Apps where the speaker button appears after a text selection.
let targetApps: Set<String> = ["app.openbot.desktop", "com.nousresearch.hermes"]

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var status: NSStatusItem!
    var panel: NSPanel!
    var button: NSButton!
    var job: Process?
    var downAt = NSPoint.zero
    var downFrame: CGRect?
    var hideTimer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu(); menu.delegate = self; status.menu = menu
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 36, height: 36), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .popUpMenu; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
        panel.hidesOnDeactivate = false; panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let bg = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 36, height: 36))
        bg.material = .menu; bg.state = .active; bg.wantsLayer = true; bg.layer?.cornerRadius = 10; bg.layer?.masksToBounds = true
        button = NSButton(frame: bg.bounds); button.isBordered = false; button.target = self; button.action = #selector(tapped)
        bg.addSubview(button); panel.contentView = bg
        refresh()
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] in self?.mouse($0) }
        if !AXIsProcessTrusted() { askPermission() }
    }

    func refresh() {
        let on = job != nil
        let img = NSImage(systemSymbolName: on ? "stop.fill" : "speaker.wave.2.fill", accessibilityDescription: on ? "Detener lectura" : "Leer con Fish Audio")
        button.image = img; button.toolTip = on ? "Detener" : "Leer con Fish Audio"; status.button?.image = img
    }

    func frontFrame(_ pid: pid_t) -> CGRect? {
        let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        guard let w = l.first(where: { ($0[kCGWindowOwnerPID as String] as? pid_t) == pid && ($0[kCGWindowLayer as String] as? Int) == 0 }),
              let b = w[kCGWindowBounds as String] as? NSDictionary else { return nil }
        return CGRect(dictionaryRepresentation: b)
    }

    func mouse(_ e: NSEvent) {
        guard let f = NSWorkspace.shared.frontmostApplication, let id = f.bundleIdentifier, targetApps.contains(id) else {
            if job == nil { panel.orderOut(nil) }
            return
        }
        let p = NSEvent.mouseLocation
        if e.type == .leftMouseDown {
            downAt = p; downFrame = frontFrame(f.processIdentifier)
            if job == nil { panel.orderOut(nil) }
            return
        }
        guard job == nil, hypot(p.x - downAt.x, p.y - downAt.y) > 6 || e.clickCount >= 2 else { return }
        guard frontFrame(f.processIdentifier) == downFrame else { return } // the window was moved or resized
        let s = (NSScreen.screens.first { $0.frame.contains(p) } ?? NSScreen.main)!.visibleFrame
        panel.setFrameOrigin(NSPoint(x: min(max(p.x + 10, s.minX), s.maxX - 40), y: min(max(p.y + 10, s.minY), s.maxY - 40)))
        panel.orderFrontRegardless()
        hideTimer?.invalidate()
        hideTimer = .scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in if self?.job == nil { self?.panel.orderOut(nil) } }
    }

    @objc func tapped() {
        if job != nil { stop(); return }
        guard AXIsProcessTrusted() else { askPermission(); return }
        copySelection { [weak self] t in
            if let t, !t.isEmpty { self?.read(t) } else { self?.panel.orderOut(nil); NSSound.beep() }
        }
    }

    // Copies the selection with Cmd+C, then puts the old clipboard back.
    func copySelection(_ done: @escaping (String?) -> Void) {
        let pb = NSPasteboard.general
        let old: [NSPasteboardItem] = (pb.pasteboardItems ?? []).map { i in
            let c = NSPasteboardItem(); for t in i.types { if let d = i.data(forType: t) { c.setData(d, forType: t) } }; return c
        }
        let before = pb.changeCount
        for down in [true, false] {
            let k = CGEvent(keyboardEventSource: nil, virtualKey: 8, keyDown: down); k?.flags = .maskCommand; k?.post(tap: .cghidEventTap)
        }
        var tries = 0
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { t in
            tries += 1
            if pb.changeCount != before {
                t.invalidate(); let s = pb.string(forType: .string)
                pb.clearContents(); if !old.isEmpty { pb.writeObjects(old) }
                done(s)
            } else if tries > 20 { t.invalidate(); done(nil) }
        }
    }

    @objc func readClipboard() {
        guard let t = NSPasteboard.general.string(forType: .string), !t.isEmpty else { NSSound.beep(); return }
        read(t)
    }

    func read(_ text: String) {
        stop()
        let r = Bundle.main.resourceURL!
        let p = Process(), input = Pipe(), err = Pipe()
        let py = "/opt/homebrew/bin/python3"
        p.executableURL = URL(fileURLWithPath: FileManager.default.isExecutableFile(atPath: py) ? py : "/usr/bin/python3")
        p.arguments = ["-I", r.appendingPathComponent("scripts/fish_say.py").path, "--speak"]
        p.standardInput = input; p.standardOutput = FileHandle.nullDevice; p.standardError = err
        p.terminationHandler = { q in
            let m = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            DispatchQueue.main.async {
                guard self.job === q else { return }
                self.job = nil; self.refresh(); self.panel.orderOut(nil)
                if q.terminationStatus != 0 { self.alert("No pude leer el texto", String(m.suffix(300))) }
            }
        }
        do { try p.run() } catch { alert("No pude iniciar la lectura", error.localizedDescription); return }
        job = p; refresh()
        DispatchQueue.global().async { try? input.fileHandleForWriting.write(contentsOf: Data(text.utf8)); try? input.fileHandleForWriting.close() }
    }

    @objc func stop() {
        let p = job; job = nil; p?.terminate(); refresh(); panel.orderOut(nil)
    }

    func alert(_ t: String, _ m: String) {
        NSApp.activate(ignoringOtherApps: true); let a = NSAlert(); a.messageText = t; a.informativeText = m; a.runModal()
    }
    @objc func askPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }
    @objc func toggleLogin() {
        do { if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() } }
        catch { alert("No pude cambiar el inicio automático", error.localizedDescription) }
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        func add(_ t: String, _ s: Selector) -> NSMenuItem { let i = m.addItem(withTitle: t, action: s, keyEquivalent: ""); i.target = self; return i }
        if job != nil { _ = add("Detener lectura", #selector(stop)) }
        _ = add("Leer texto copiado", #selector(readClipboard))
        m.addItem(.separator())
        if !AXIsProcessTrusted() { _ = add("Dar permiso de Accesibilidad…", #selector(askPermission)) }
        add("Abrir al iniciar sesión", #selector(toggleLogin)).state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(withTitle: "Salir", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }
    func applicationWillTerminate(_ n: Notification) { job?.terminate() }
}
signal(SIGPIPE, SIG_IGN)
let app = NSApplication.shared, d = App()
app.delegate = d; app.setActivationPolicy(.accessory); app.run()
