//
//  CryptoBeatApp.swift
//  CryptoBeat
//
//  Created by Aslam Anver on 2026-06-16.
//

import SwiftUI
import ServiceManagement

@main
struct CryptoBeatApp: App {
    
    @NSApplicationDelegateAdaptor(MenuBarManager.self) var menuBarManager
    
    var body: some Scene {
        Settings { EmptyView() }
    }
}

// MARK: - Menu Bar Manager

class MenuBarManager: NSObject, NSApplicationDelegate {
    
    var statusItem: NSStatusItem!
    var timer: Timer?
    var lastPrice: Double = 0
    var lastTitle: String = ""
    
    func applicationDidFinishLaunching(_ notification: Notification) {

        // Commands used internally by the app and the installer scripts
        // (the process exits right after)
        let args = CommandLine.arguments
        if args.contains("--register-agent") {
            // Clean up the "Open at Login" item used by older versions
            try? SMAppService.mainApp.unregister()
            // macOS pins the agent to the code signature of the build that
            // registered it, so after an app update the old registration can't
            // start the new binary: always re-register to refresh it.
            if agentService.status == .enabled {
                try? agentService.unregister()
                // launchd removes the old job asynchronously; registering
                // before it's gone silently keeps the stale job
                for _ in 0..<50 where agentJobLoaded() {
                    Thread.sleep(forTimeInterval: 0.1)
                }
            }
            do {
                try agentService.register()
                exit(0)
            } catch {
                FileHandle.standardError.write("Failed to register agent: \(error)\n".data(using: .utf8)!)
                exit(1)
            }
        }
        if args.contains("--unregister") {
            try? agentService.unregister()
            try? SMAppService.mainApp.unregister()
            exit(0)
        }

        // Opened normally (by the installer's postinstall script): hand over to
        // the background agent, which runs the actual menu bar item. Exits if
        // the agent took over; otherwise continues and runs as a normal app.
        if !runningAsAgent {
            handOverToAgent()
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            button.title = "🚀 Loading..."
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        }
        
        setupMenu()
        
        fetchBTCPrice()
        timer = Timer.scheduledTimer(timeInterval: 10, // Bybit refresh every 10s
                                     target: self,
                                     selector: #selector(fetchBTCPrice),
                                     userInfo: nil,
                                     repeats: true)
    }

    // MARK: - Background Agent

    // Agent plist embedded in the app at
    // Contents/Library/LaunchAgents/com.crbeat.CryptoBeat.agent.plist
    // It shows under System Settings > General > Login Items & Extensions >
    // Background App Activity, starts at login and restarts after a crash.
    static let agentLabel = "com.crbeat.CryptoBeat.agent"
    var agentService: SMAppService { SMAppService.agent(plistName: "\(Self.agentLabel).plist") }

    // launchd sets XPC_SERVICE_NAME to the job label
    var runningAsAgent: Bool {
        ProcessInfo.processInfo.environment["XPC_SERVICE_NAME"] == Self.agentLabel
    }

    func handOverToAgent() {
        // Switched off by the user in Background App Activity: respect that
        // and run this one session as a normal app (no start at login)
        if agentService.status == .requiresApproval { return }

        if startAgent() { exit(0) }

        // Right after an install or update macOS needs up to ~30s before the
        // new build may run as the agent. Meanwhile run here (the price shows
        // immediately) and keep retrying; quit once the agent has taken over.
        DispatchQueue.global(qos: .utility).async {
            for _ in 0..<24 {
                Thread.sleep(forTimeInterval: 5)
                if self.startAgent() { exit(0) }
            }
        }
    }

    // Registers the embedded agent and starts it.
    // Returns true once the agent process is actually running.
    func startAgent() -> Bool {
        if agentRunning() { return true }

        // Register in a child process: registering from a process launched
        // via Finder/LaunchServices can pin the agent to a stale signature
        let register = Process()
        register.executableURL = Bundle.main.executableURL
        register.arguments = ["--register-agent"]
        register.standardOutput = FileHandle.nullDevice
        register.standardError = FileHandle.nullDevice
        guard (try? register.run()) != nil else { return false }
        register.waitUntilExit()
        guard agentService.status == .enabled else { return false }

        launchctl("kickstart", "gui/\(getuid())/\(Self.agentLabel)")
        for _ in 0..<20 {
            if agentRunning() { return true }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return false
    }

    func agentRunning() -> Bool {
        launchctlOutput("print", "gui/\(getuid())/\(Self.agentLabel)")
            .contains("\tstate = running")
    }

    func agentJobLoaded() -> Bool {
        launchctl("print", "gui/\(getuid())/\(Self.agentLabel)") == 0
    }

    func launchctlOutput(_ args: String...) -> String {
        let p = Process()
        let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return "" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    func launchctl(_ args: String...) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return -1 }
        p.waitUntilExit()
        return p.terminationStatus
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
    }
    
    // MARK: - Dropdown Menu
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    // MARK: - Uninstall

    // Removes the background agent, the app and the installer receipt.
    // The work is done by Contents/Resources/uninstall.sh (added by
    // build-final.sh), detached from this process because unregistering the
    // agent terminates it. Installed "for all users" (in /Library) it needs
    // an administrator password; "for me only" (in ~/Library) it doesn't.
    @objc func uninstallApp() {
        NSApp.activate(ignoringOtherApps: true)

        let userInstall = Bundle.main.bundlePath.hasPrefix(NSHomeDirectory() + "/")

        let confirm = NSAlert()
        confirm.alertStyle = .warning
        confirm.messageText = "Uninstall CryptoBeat?"
        confirm.informativeText = "CryptoBeat will be removed from your Mac and will no longer start at login."
            + (userInstall ? "" : " You will be asked for an administrator password.")
        let uninstallButton = confirm.addButton(withTitle: "Uninstall")
        uninstallButton.hasDestructiveAction = true
        confirm.addButton(withTitle: "Cancel")
        guard confirm.runModal() == .alertFirstButtonReturn else { return }

        guard let script = Bundle.main.path(forResource: "uninstall", ofType: "sh") else {
            showError("The uninstaller is missing from this copy of CryptoBeat.")
            return
        }

        // Run the script in its own session (setsid): when this app exits,
        // launchd kills everything left in the agent's process group, which
        // would otherwise include the uninstaller. The detach is synchronous:
        // the launcher returns only after the child has called setsid(), so
        // exiting right after can't kill it.
        let detach = "use POSIX; pipe(R, W); if (fork()) { close W; <R>; exit 0 } "
            + "close R; POSIX::setsid(); open STDIN, q(</dev/null); "
            + "open STDOUT, q(>/dev/null); open STDERR, q(>&STDOUT); close W; exec @ARGV"

        if userInstall {
            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
            launcher.arguments = ["-e", detach, "/bin/bash", script, String(getuid())]
            do {
                try launcher.run()
                launcher.waitUntilExit()
            } catch {
                showError(error.localizedDescription)
                return
            }
        } else {
            // As root. The path is fixed and contains no quotes.
            let command = "/usr/bin/perl -e '\(detach)' /bin/bash '\(script)' \(getuid())"
            let source = """
            do shell script "\(command)" ¬
                with prompt "CryptoBeat wants to uninstall itself." with administrator privileges
            """
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)

            if let error = error {
                // -128 = user clicked Cancel in the password dialog
                if (error[NSAppleScript.errorNumber] as? Int) != -128 {
                    showError(error[NSAppleScript.errorMessage] as? String ?? "Unknown error")
                }
                return
            }
        }

        // Clean exit: launchd won't restart the agent (KeepAlive only after
        // a crash), and the detached script finishes the removal
        exit(0)
    }

    func showError(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Couldn't uninstall CryptoBeat"
        alert.informativeText = message
        alert.runModal()
    }
    
    func setupMenu() {
        
        let menu = NSMenu()
        
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build   = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        let infoItem = NSMenuItem(title: "CryptoBeat v\(version) (\(build))",
                                  action: nil,
                                  keyEquivalent: "")
        infoItem.isEnabled = false
        menu.addItem(infoItem)
        menu.addItem(NSMenuItem.separator())
        
        let refreshItem = NSMenuItem(title: "Refresh",
                                     action: #selector(fetchBTCPrice),
                                     keyEquivalent: "")
        menu.addItem(refreshItem)
        menu.addItem(NSMenuItem.separator())
        
        let uninstallItem = NSMenuItem(title: "Uninstall CryptoBeat…",
                                       action: #selector(uninstallApp),
                                       keyEquivalent: "")
        uninstallItem.target = self
        menu.addItem(uninstallItem)
        menu.addItem(NSMenuItem.separator())
        
        let quitItem = NSMenuItem(title: "Quit",
                                  action: #selector(quitApp),
                                  keyEquivalent: "")
        menu.addItem(quitItem)
        statusItem.menu = menu
    }
    
    // MARK: - Fetch BTC Price via Bybit API
    
    @objc func fetchBTCPrice() {
        
        // Docs: https://bybit-exchange.github.io/docs/v5/market/tickers
        let urlString = "https://api.bybit.com/v5/market/tickers?category=spot&symbol=SPCXXUSDT"
        
        guard let url = URL(string: urlString) else { return }
        
        URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            guard let self = self, let data = data, error == nil else {
                DispatchQueue.main.async {
                    if self?.lastTitle.isEmpty == false {
                        // Keep last known data + offline icon
                        self?.statusItem.button?.title = "✈ \(self?.lastTitle ?? "")"
                    } else {
                        self?.statusItem.button?.title = "🚀 Offline"
                    }
                }
                return
            }
            
            do {
                /*
                 Bybit response shape:
                 {
                 "result": {
                 "list": [
                 {
                 "symbol": "BTCUSDT",
                 "lastPrice": "67432.50",
                 "price24hPcnt": "0.0231",   // +2.31%
                 "highPrice24h": "68000.00",
                 "lowPrice24h":  "66500.00"
                 }
                 ]
                 }
                 }
                 */
                if let json     = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let result   = json["result"]   as? [String: Any],
                   let list     = result["list"]   as? [[String: Any]],
                   let ticker   = list.first,
                   let priceStr = ticker["lastPrice"]    as? String,
                   let pctStr   = ticker["price24hPcnt"] as? String,
                   let price    = Double(priceStr),
                   let pct      = Double(pctStr) {
                    
                    let formattedPrice = self.formatPrice(price)
                    let formattedPct   = self.formatPercent(pct)
                    let arrow          = pct >= 0 ? "😊" : "😭"
                    let title = "🚀 \(formattedPrice)  \(arrow)\(formattedPct)"
                    
                    DispatchQueue.main.async {
                        self.statusItem.button?.title = title
                        self.statusItem.button?.contentTintColor = nil
                        self.lastTitle = title
                    }
                    
                    self.lastPrice = price
                }
            } catch {
                DispatchQueue.main.async {
                    if self.lastTitle.isEmpty == false {
                        self.statusItem.button?.title = "✈ \(self.lastTitle)"
                    } else {
                        self.statusItem.button?.title = "🚀 Offline"
                    }
                }
            }
        }.resume()
    }
    
    // MARK: - Formatters
    
    func formatPrice(_ price: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        formatter.groupingSeparator = ","
        formatter.usesGroupingSeparator = true
        let number = formatter.string(from: NSNumber(value: price)) ?? "\(Int(price))"
        return "$\(number)"
    }
    
    func formatPercent(_ value: Double) -> String {
        let pct = value * 100
        return String(format: "%.2f%%", abs(pct))
    }
}
