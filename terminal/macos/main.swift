import AppKit
import WebKit
import Darwin

func quoted(_ text: String) -> String {
    let data = try! JSONSerialization.data(withJSONObject: [text])
    let array = String(data: data, encoding: .utf8)!
    return String(array.dropFirst().dropLast())
}
func diagnostic(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }

final class TerminalWindow: NSObject, NSWindowDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    let window: NSWindow
    let web: WKWebView
    let queue = DispatchQueue(label: "org.femtoemacs.cclsh.pty")
    var fd: Int32 = -1
    var pid: pid_t = 0
    var reader: DispatchSourceRead?
    var writer: DispatchSourceWrite?
    var process: DispatchSourceProcess?
    var readSuspended = false
    var outputID = 0
    var input = Data()
    var inputOffset = 0
    var inputID = 0
    var closed = false
    var fontSize: Int = max(10, min(36, UserDefaults.standard.integer(forKey: "fontSize") == 0 ? 16 : UserDefaults.standard.integer(forKey: "fontSize")))
    var testTimer: Timer?
    var lastTestScreen = ""
    var testStage = 0
    var selfTestPassed = false
    var testDeadline = Date().addingTimeInterval(30)
    var expectedGeometry = ""
    private let trustedPage = Bundle.main.resourceURL!.appendingPathComponent("terminal/index.html").standardizedFileURL
    let selfTest: Bool
    init(selfTest: Bool = false) {
        self.selfTest = selfTest
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        web = WKWebView(frame: .zero, configuration: config)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        super.init()
        window.title = "CCLSH"
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "org.femtoemacs.cclsh.terminal"
        window.minSize = NSSize(width: 500, height: 300)
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.center()
        config.userContentController.add(self, name: "terminal")
        web.navigationDelegate = self
        let page = Bundle.main.resourceURL!.appendingPathComponent("terminal/index.html")
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        window.makeKeyAndOrderFront(nil)
    }
    func js(_ code: String, completion: ((Any?) -> Void)? = nil) {
        guard !closed else { return }
        web.evaluateJavaScript(code) { value, error in
            if let error = error { diagnostic("CCLSH display: \(error.localizedDescription)") }
            completion?(value)
        }
    }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard !closed, message.frameInfo.isMainFrame, message.frameInfo.request.url?.standardizedFileURL == trustedPage,
              let value = message.body as? [String: Any], let type = value["type"] as? String else { return }
        switch type {
        case "ready":
            guard pid == 0, let cols = value["cols"] as? Int, let rows = value["rows"] as? Int else { return }
            start(cols: cols, rows: rows)
            js("terminalZoom(\(fontSize))")
        case "tab-action":
            guard let action=value["action"] as? String, let app=NSApp.delegate as? AppDelegate else { return }
            switch action {
            case "tab": app.newTabFrom(self)
            case "xtab": window.performClose(nil)
            case "ntab": selectAdjacentTab(1)
            case "ptab": selectAdjacentTab(-1)
            default: break
            }
        case "input":
            guard let text = value["data"] as? String, let data = Data(base64Encoded: text), data.count <= 16384,
                  let id = value["id"] as? Int else { return }
            queue.async { [weak self] in
                guard let self = self, !self.closed, self.fd >= 0, self.input.isEmpty else { return }
                self.input = data; self.inputOffset = 0; self.inputID = id
                let source = DispatchSource.makeWriteSource(fileDescriptor: self.fd, queue: self.queue)
                self.writer = source
                source.setEventHandler { [weak self] in self?.flushInput() }
                source.activate()
            }
        case "ack":
            guard let id = value["id"] as? Int else { return }
            queue.async { [weak self] in
                guard let self = self, self.readSuspended, id == self.outputID else { return }
                self.readSuspended = false; self.reader?.resume()
            }
        case "resize":
            guard let cols = value["cols"] as? Int, let rows = value["rows"] as? Int else { return }
            queue.async { [weak self] in
                guard let self = self, self.fd >= 0,
                      cclsh_pty_resize(self.fd, Int32(cols), Int32(rows)) == 0,
                      self.selfTest else { return }
                DispatchQueue.main.async {
                    guard self.testStage == 4 else { return }
                    self.testStage = 5
                    self.expectedGeometry = "GUI_GEOMETRY=\(rows)x\(cols)"
                    self.type("(multiple-value-bind (r c) (cclsh::terminal-size) (format t \"GUI_GEOMETRY=~Dx~D~%\" r c) (values))\r")
                }
            }
        default: break
        }
    }
    func start(cols: Int, rows: Int) {
        let shell = Bundle.main.resourceURL!.appendingPathComponent("runtime/cclsh").path
        let cwd = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        fd = cclsh_pty_spawn(shell, cwd, Int32(cols), Int32(rows), &pid)
        guard fd >= 0 else {
            let error = String(cString: strerror(errno))
            diagnostic("CCLSH could not start: \(error)")
            let alert = NSAlert(); alert.messageText = "CCLSH could not start"; alert.informativeText = error; alert.runModal()
            NSApp.terminate(nil); return
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        reader = source
        source.setEventHandler { [weak self] in self?.readOutput() }
        source.activate()
        let monitor = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        process = monitor
        monitor.setEventHandler { [weak self] in
            guard let self = self, !self.closed else { return }
            var status: Int32 = 0; _ = waitpid(self.pid, &status, 0); self.pid = 0
            if self.selfTest { self.testFail("shell exited before graphical checks completed (status \(status))") }
            self.window.close()
        }
        monitor.activate()
        if selfTest {
            testTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in self?.testTick() }
        }
    }
    func readOutput() {
        guard !closed, fd >= 0 else { return }
        var bytes = [UInt8](repeating: 0, count: 16384)
        let count = Darwin.read(fd, &bytes, bytes.count)
        if count < 0 && (errno == EAGAIN || errno == EINTR) { return }
        guard count > 0 else {
            reader?.cancel(); reader = nil
            DispatchQueue.main.async { [weak self] in
                guard let self=self, !self.closed else { return }
                if self.selfTest { self.testFail("shell PTY closed before graphical checks completed") }
                self.window.close()
            }
            return
        }
        let encoded = Data(bytes.prefix(count)).base64EncodedString()
        outputID += 1; let id = outputID
        readSuspended = true; reader?.suspend()
        DispatchQueue.main.async { [weak self] in self?.js("receiveBase64('\(encoded)',\(id))") }
    }
    func flushInput() {
        guard !closed, fd >= 0 else { return }
        while inputOffset < input.count {
            let count = input.withUnsafeBytes { bytes in Darwin.write(fd, bytes.baseAddress!.advanced(by: inputOffset), input.count - inputOffset) }
            if count < 0 && errno == EINTR { continue }
            if count < 0 && errno == EAGAIN { return }
            if count <= 0 { return }
            inputOffset += count
        }
        let id = inputID
        input.removeAll(keepingCapacity: false); inputOffset = 0
        writer?.cancel(); writer = nil
        DispatchQueue.main.async { [weak self] in self?.js("inputAccepted(\(id))") }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if !selfTest && fd >= 0 && pid > 0 && cclsh_pty_foreground(fd) > 0 && cclsh_pty_foreground(fd) != pid {
            let alert = NSAlert(); alert.messageText = "Close this terminal?"
            alert.informativeText = "A command is still running in this window."
            alert.addButton(withTitle: "Close"); alert.addButton(withTitle: "Cancel")
            return alert.runModal() == .alertFirstButtonReturn
        }
        return true
    }
    func windowWillClose(_ notification: Notification) {
        if selfTest && !selfTestPassed { testFail("test window closed before completion") }
        testTimer?.invalidate(); testTimer = nil
        closed = true
        web.configuration.userContentController.removeScriptMessageHandler(forName: "terminal")
        process?.cancel(); process = nil
        let child = pid; pid = 0
        queue.async { [self] in
            if readSuspended { readSuspended = false; reader?.resume() }
            reader?.cancel(); reader = nil; writer?.cancel(); writer = nil
            if fd >= 0 { Darwin.close(fd); fd = -1 }
            if child > 0 {
                kill(child, SIGHUP)
                DispatchQueue.global().async {
                    for _ in 0..<20 { if waitpid(child, nil, WNOHANG) != 0 { return }; usleep(50000) }
                    kill(child, SIGKILL); _ = waitpid(child, nil, 0)
                }
            }
        }
        (NSApp.delegate as? AppDelegate)?.remove(self)
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = navigationAction.request.url?.standardizedFileURL == trustedPage && navigationAction.navigationType != .linkActivated
        decisionHandler(allowed ? .allow : .cancel)
    }
    func copySelection() { js("terminalCopy()") { value in if let text = value as? String, !text.isEmpty { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string) } } }
    func paste() { if let text = NSPasteboard.general.string(forType: .string) { js("terminalPaste(\(quoted(text)))") } }
    func zoom(_ delta: Int) { fontSize = delta == 0 ? 16 : max(10,min(36,fontSize + delta)); UserDefaults.standard.set(fontSize, forKey: "fontSize"); js("terminalZoom(\(fontSize))") }
    func type(_ text: String) { js("terminalTestInput(\(quoted(text)))") }
    func selectAdjacentTab(_ delta: Int) {
        guard let group = window.tabGroup,
              let index = group.windows.firstIndex(where: { $0 === window }),
              !group.windows.isEmpty else { return }
        let count = group.windows.count
        let target = group.windows[(index + delta + count) % count]
        group.selectedWindow = target
        target.makeKeyAndOrderFront(nil)
    }
    func testFail(_ text: String) { diagnostic("FAIL independent app: \(text)\nTerminal screen:\n\(lastTestScreen)"); exit(1) }
    // Regressions arrow-beep, ctrl-slash-undo and app-locale: xterm.js in
    // screen-reader mode left arrows uncancelled, so the hidden text box
    // beeped; it sent nothing for C-/; and the shell had no locale.
    func testKeys(then next: @escaping () -> Void) {
        // Regression key-repeat-held-letter: a held letter must repeat
        guard !UserDefaults.standard.bool(forKey: "ApplePressAndHoldEnabled") else {
            testFail("press and hold is on: a held letter (Vim's j) would not repeat"); return
        }
        let box = "document.querySelector('.xterm-helper-textarea')"
        let arrow = "(()=>{const e=new KeyboardEvent('keydown',{key:'ArrowLeft',code:'ArrowLeft',bubbles:true,cancelable:true});Object.defineProperty(e,'keyCode',{get:()=>37});\(box).dispatchEvent(e);return e.defaultPrevented})()"
        js(arrow) { value in
            guard let cancelled = value as? Bool, cancelled else { self.testFail("an arrow key reached the hidden text box, which beeps"); return }
            self.type("\u{15}locale charmap\r")
            // Wait for the foreground reader to announce itself. It reads
            // one line, so the test never sends an EOF to the shell prompt.
            var startedReader = false
            var sentKey = false
            let deadline = Date().addingTimeInterval(15)
            self.testTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] timer in
                guard let self = self else { timer.invalidate(); return }
                if Date() > deadline { self.testFail("locale or C-/ check timed out"); return }
                self.js("terminalScreen()") { value in
                    guard let screen = value as? String else { return }
                    self.lastTestScreen = screen
                    let lines = screen.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                    if !startedReader && lines.contains("UTF-8") {
                        startedReader = true
                        self.type("sh -c 'echo CCLSH_KEY_READY; IFS= read -r key && printf \"%s\\n\" \"$key\" | od -An -tx1'\r")
                    }
                    if !sentKey && lines.contains("CCLSH_KEY_READY") {
                        sentKey = true
                        self.js("\(box).dispatchEvent(new KeyboardEvent('keydown',{key:'/',code:'Slash',ctrlKey:true,bubbles:true,cancelable:true}))")
                        self.type("\r")
                    }
                    guard sentKey, lines.contains(where: { $0.range(of: "^1f +0a$", options: .regularExpression) != nil }) else { return }
                    timer.invalidate(); self.testTimer = nil
                    diagnostic("PASS keys and locale: arrows cancelled (no beep), C-/ sends 0x1F, UTF-8 without LANG, held letters repeat")
                    self.testScreenReader(then: next)
                }
            }
        }
    }
    // (screen-reader) turns xterm.js's screen-reader mode on, and
    // (screen-reader nil) off again.
    func testScreenReader(then next: @escaping () -> Void) {
        func mode(_ expected: Bool, _ label: String, _ after: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.js("term.options.screenReaderMode") { value in
                    guard let on = value as? Bool, on == expected else { self.testFail("\(label) did not set the screen-reader mode"); return }
                    after()
                }
            }
        }
        type("(screen-reader)\r")
        mode(true, "(screen-reader)") {
            self.type("(screen-reader nil)\r")
            mode(false, "(screen-reader nil)") {
                diagnostic("PASS screen reader: (screen-reader) on and (screen-reader nil) off")
                next()
            }
        }
    }
    func testTabs() {
        guard let app=NSApp.delegate as? AppDelegate else { testFail("missing app delegate");return }
        window.makeKeyAndOrderFront(nil);type("(tab)\r")
        var stage=0
        var other:TerminalWindow?
        let deadline=Date().addingTimeInterval(25)
        testTimer=Timer.scheduledTimer(withTimeInterval:0.2,repeats:true) { [weak self] timer in
            guard let self=self else { timer.invalidate();return }
            if Date()>deadline { self.testFail("Lisp tab commands timed out at stage \(stage)");return }
            if stage==0 {
                if app.sessions.count==2 {
                    other=app.sessions.last
                    guard other !== self, self.window.tabbedWindows?.count==2 else { self.testFail("tab not grouped");return }
                    stage=1
                }
                return
            }
            guard let second=other else { return }
            if stage==3 {
                if self.window.tabGroup?.selectedWindow === self.window { stage=4;self.type("(ntab)\r") };return
            }
            if stage==4 {
                if self.window.tabGroup?.selectedWindow === second.window { stage=5;second.type("(xtab)\r") };return
            }
            if stage==5 {
                if app.sessions.count==1 {
                    guard !self.closed && self.pid>0 else { self.testFail("closing tab damaged sibling");return }
                    stage=6;self.type("(+ 800000 123)\r")
                };return
            }
            let target=stage==6 ? self : second
            target.js("terminalScreen()") { value in
                guard let text=value as? String else { return }
                if stage == 1 {
                    self.lastTestScreen = "New tab (PID \(second.pid)):\n\(text)"
                }
                if stage==1 && text.contains("(CCLSH-USER)") {
                    guard second.pid>0 && second.pid != self.pid else { self.testFail("tabs share shell");return }
                    stage=2;second.type("(+ 700000 321)\r")
                } else if stage==2 && text.components(separatedBy:"\n").contains(where:{$0.trimmingCharacters(in:.whitespaces)=="700321"}) {
                    stage=3
                    self.js("terminalScreen()") { original in
                        guard let original=original as? String, !original.contains("700321") else { self.testFail("tab output leaked");return }
                        second.type("(ptab)\r")
                    }
                } else if stage==6 && text.components(separatedBy:"\n").contains(where:{$0.trimmingCharacters(in:.whitespaces)=="800123"}) {
                    stage=7;timer.invalidate();self.testTimer=nil
                    diagnostic("PASS Lisp tabs: (tab), (ptab), (ntab), (xtab), separate shells/output and surviving sibling")
                    self.selfTestPassed=true;self.window.close()
                }
            }
        }
    }
    func testTick() {
        guard Date() < testDeadline else { testFail("timed out at stage \(testStage)"); return }
        js("terminalScreen()") { [weak self] value in
            guard let self = self, let screen = value as? String else { return }
            self.lastTestScreen = screen
            let lines = screen.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            switch self.testStage {
            case 0:
                if screen.contains("(CCLSH-USER)") && screen.contains("$") { self.testStage = 1; self.type("(nta\t)\r(+ 123000 456)\r") }
            case 1:
                if let index = lines.firstIndex(of: "123456") {
                    guard screen.contains("(ntab)"), index > 0, lines[index-1].contains("(+ 123000 456)") else { self.testFail("answer did not stay below command"); return }
                    self.testStage = 2; self.type("echo \"ação β 医 😀\"\r")
                }
            case 2:
                if lines.contains("ação β 医 😀") {
                    self.testStage = 3; self.type("sleep 30\r")
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.type("\u{03}"); self.type("(+ 987000 654)\r") }
                }
            case 3:
                if lines.contains("987654") { self.testStage = 4; self.window.setContentSize(NSSize(width: 800,height: 500)) }
            case 5:
                if lines.contains(self.expectedGeometry) {
                    self.testStage = 6; self.testTimer?.invalidate(); self.testTimer = nil
                    let finish = {
                        diagnostic("PASS independent app: bundled shell, rendered command/answer order, Unicode, Ctrl-C, resize and PTY geometry")
                        self.testKeys { self.testTabs() }
                    }
                    if let index=CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > index+1 {
                        self.web.takeSnapshot(with: nil) { image, error in
                            if let image=image, let tiff=image.tiffRepresentation, let bitmap=NSBitmapImageRep(data:tiff), let png=bitmap.representation(using:.png,properties:[:]) {
                                try? png.write(to:URL(fileURLWithPath:CommandLine.arguments[index+1]))
                            } else { self.testFail("snapshot failed: \(String(describing:error))") }
                            finish()
                        }
                    } else { finish() }
                }
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var sessions = [TerminalWindow]()
    var active: TerminalWindow? { sessions.first { $0.window === NSApp.keyWindow } }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let bar=NSMenu(); NSApp.mainMenu=bar
        let app=NSMenu(); let root=NSMenuItem(); root.submenu=app;bar.addItem(root)
        app.addItem(withTitle:"About CCLSH",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator());app.addItem(withTitle:"Quit CCLSH",action:#selector(quit),keyEquivalent:"q").target=self
        func menu(_ title:String)->NSMenu { let item=NSMenuItem();let m=NSMenu(title:title);item.submenu=m;bar.addItem(item);return m }
        let file=menu("File");file.addItem(withTitle:"New Window",action:#selector(newWindow),keyEquivalent:"n").target=self
        file.addItem(withTitle:"New Tab",action:#selector(newTab),keyEquivalent:"t").target=self
        file.addItem(withTitle:"Close Tab",action:#selector(closeWindow),keyEquivalent:"w").target=self
        let edit=menu("Edit");edit.addItem(withTitle:"Copy",action:#selector(copyText),keyEquivalent:"c").target=self
        edit.addItem(withTitle:"Paste",action:#selector(pasteText),keyEquivalent:"v").target=self
        edit.addItem(withTitle:"Select All",action:#selector(selectAll),keyEquivalent:"a").target=self
        let view=menu("View");view.addItem(withTitle:"Larger Text",action:#selector(larger),keyEquivalent:"=").target=self
        view.addItem(withTitle:"Smaller Text",action:#selector(smaller),keyEquivalent:"-").target=self
        view.addItem(withTitle:"Actual Size",action:#selector(actual),keyEquivalent:"0").target=self
        view.addItem(withTitle:"Clear Scrollback",action:#selector(clear),keyEquivalent:"k").target=self
        let windows=menu("Window");NSApp.windowsMenu=windows
        windows.addItem(withTitle:"Minimize",action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        let next=windows.addItem(withTitle:"Next Tab",action:#selector(nextTab),keyEquivalent:"]");next.keyEquivalentModifierMask=[.command,.shift];next.target=self
        let previous=windows.addItem(withTitle:"Previous Tab",action:#selector(previousTab),keyEquivalent:"[");previous.keyEquivalentModifierMask=[.command,.shift];previous.target=self
        newWindow();NSApp.activate(ignoringOtherApps:true)
    }
    @objc func newWindow() { let previous=NSWindow.allowsAutomaticWindowTabbing;NSWindow.allowsAutomaticWindowTabbing=false
        sessions.append(TerminalWindow(selfTest:CommandLine.arguments.contains("--self-test")))
        NSWindow.allowsAutomaticWindowTabbing=previous }
    @objc func newTab() {
        guard let current=active else { newWindow();return }
        newTabFrom(current)
    }
    func newTabFrom(_ current: TerminalWindow) {
        let session=TerminalWindow()
        sessions.append(session)
        current.window.addTabbedWindow(session.window,ordered:.above)
        session.window.makeKeyAndOrderFront(nil)
    }
    @objc func newWindowForTab(_ sender: Any?) { newTab() }
    @objc func nextTab() { active?.selectAdjacentTab(1) }
    @objc func previousTab() { active?.selectAdjacentTab(-1) }
    @objc func closeWindow() { active?.window.performClose(nil) }
    @objc func quit() { for session in sessions { if !session.windowShouldClose(session.window) { return } }; for session in Array(sessions) { session.window.close() };NSApp.terminate(nil) }
    @objc func copyText() { active?.copySelection() }
    @objc func pasteText() { active?.paste() }
    @objc func selectAll() { active?.js("terminalSelectAll()") }
    @objc func clear() { active?.js("terminalClear()") }
    @objc func larger() { active?.zoom(1) }
    @objc func smaller() { active?.zoom(-1) }
    @objc func actual() { active?.zoom(0) }
    func remove(_ session:TerminalWindow) { sessions.removeAll { $0 === session } }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
}
// Holding a key repeats it, as in Terminal.app.  macOS's press and hold,
// on by default, waits instead to offer the accent menu (e: é è ê), so a
// held j or k in Vim or Chezweb moved once and stopped.  Registered, not
// written: the user's preferences are not changed.
UserDefaults.standard.register(defaults: ["ApplePressAndHoldEnabled": false])
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let delegate=AppDelegate(); app.delegate=delegate
app.run()
