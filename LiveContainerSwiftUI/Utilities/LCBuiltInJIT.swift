// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Built-in StikJIT: the Settings-side glue.
//
// The helper (LCJITHelper.appex) attaches a debugger through StikJIT, which
// reaches this iPhone's own Remote Pairing service through LocalDevVPN's
// loopback tunnel (10.7.0.1:49152). It needs a pairing file: the one imported
// here (StikDebug's, or one made with idevice_pair) is kept in LiveContainer's
// own container at LCJITPairingPath() and handed to the helper with each
// request.
//
// The script for an app: its own jitLaunchScriptJs (base64, the .js picked in
// the app's settings) as "js:<base64>"; else the default picked in Settings >
// JIT, "universal" (StikJIT's universal.js, brk #0xf00d) or "legacy" (legacy.js,
// brk #0x69, for the apps that use the legacy breakpoint).

import Foundation
import Network
import UIKit

enum LCBuiltInJIT {
    /// Set in Settings before LiveContainer restarts into the guest; read and
    /// cleared by LiveContainerMain (LCBootstrap.m) just before invokeAppMain.
    static let pendingKey = "LCBuiltInJIT"
    /// The script for the next classic launch ("universal", "legacy", "js:<base64>").
    static let scriptKey = "LCBuiltInJITScript"
    /// Settings > JIT: the default script for apps without one of their own, in
    /// the app group defaults: "auto" (the default when nothing is stored: read
    /// the app's code, see detectedScriptKind), "universal" or "legacy".
    static let scriptKindKey = "LCBuiltInJITScriptKind"
    /// Multitask: the app group defaults LiveProcess.appex waits on (LCBootstrap.m)
    /// and that LiveContainer (the UI) clears when the helper failed to start.
    static let sharedPendingKey = "LCBuiltInJITShared"
    static let sharedScriptKey = "LCBuiltInJITSharedScript"
    /// Optional: the Remote Pairing port, when 49152 isn't it. The helper sends
    /// it to StikJIT; unset, StikJIT looks for the port itself.
    static let portKey = "LCBuiltInJITPort"
    /// What the helper said last (written by LCJITHelperLauncher.m).
    static let lastResultKey = "LCBuiltInJITLastResult"

    static var pairingPath: String { LCJITPairingPath() }

    static var pairingData: Data? {
        guard let data = FileManager.default.contents(atPath: pairingPath), !data.isEmpty else { return nil }
        return data
    }

    static var hasPairing: Bool { pairingData != nil }

    /// Whether LiveContainer itself is signed with get-task-allow, the
    /// entitlement a debugger needs to attach to a process: StikJIT's guide
    /// asks the host to check it before starting the helper.
    static var hostHasGetTaskAllow: Bool { LCJITHostHasGetTaskAllow() }

    static func importPairing(from url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else {
            throw NSError(domain: "LCBuiltInJIT", code: 1, userInfo: [NSLocalizedDescriptionKey: "That file is empty."])
        }
        let destination = URL(fileURLWithPath: pairingPath)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: destination, options: [.atomic, .completeFileProtection])
    }

    static func removePairing() {
        try? FileManager.default.removeItem(atPath: pairingPath)
    }

    enum Tunnel: Equatable {
        case up
        case down
        /// iOS refused the connection: Local Network access is off for LiveContainer.
        case localNetworkDenied
    }

    /// Whether LocalDevVPN's tunnel answers: a TCP connection to the device's
    /// Remote Pairing service on 10.7.0.1:49152 (only this iPhone answers there).
    static func probeTunnel(timeout: TimeInterval = 1.5) async -> Tunnel {
        guard let port = NWEndpoint.Port(rawValue: 49152) else { return .down }
        let connection = NWConnection(host: "10.7.0.1", port: port, using: .tcp)
        let queue = DispatchQueue(label: "com.kdt.livecontainer.jit.tunnel-probe")
        return await withCheckedContinuation { continuation in
            final class Once: @unchecked Sendable { var answered = false }
            let once = Once()
            let answer: @Sendable (Tunnel) -> Void = { tunnel in
                guard !once.answered else { return }
                once.answered = true
                connection.cancel()
                continuation.resume(returning: tunnel)
            }
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    answer(.up)
                case .waiting, .failed:
                    answer(connection.currentPath?.unsatisfiedReason == .localNetworkDenied ? .localNetworkDenied : .down)
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { answer(.down) }
        }
    }

    /// Opens LocalDevVPN to connect it, coming back to LiveContainer's URL
    /// scheme; the App Store page when it isn't installed.
    static func connectLocalDevVPN() {
        let scheme = LCUtils.appUrlScheme() ?? "livecontainer"
        guard let url = URL(string: "localdevvpn://enable?scheme=\(scheme)") else { return }
        UIApplication.shared.open(url, options: [:]) { opened in
            if !opened, let store = URL(string: "https://apps.apple.com/app/localdevvpn/id6755608044") {
                UIApplication.shared.open(store)
            }
        }
    }

    /// Asks the helper to ready the device (reach it through the tunnel, mount
    /// Apple's developer disk image). Blocking: call off the main thread.
    static func prepareBlocking(timeout: TimeInterval) -> (ok: Bool, summary: String, log: [String]) {
        guard let pairing = pairingData else {
            return (false, "lc.jit.builtin.importFirst".loc, [])
        }
        var request: [AnyHashable: Any] = ["op": "prepare", "pairing": pairing]
        if let port = UserDefaults.standard.object(forKey: portKey) as? Int, port > 0, port <= 65535 {
            request["port"] = port
        }
        var error: NSError?
        guard let reply = LCJITHelperRun(request, timeout, &error) else {
            return (false, error?.localizedDescription ?? "The JIT helper did not answer.", [])
        }
        let ok = (reply["ok"] as? Bool) ?? false
        let summary = (reply["summary"] as? String) ?? ""
        let log = (reply["log"] as? [String]) ?? []
        return (ok, summary, log)
    }

    /// What the helper reports for Settings > JIT (op "status"): whether the
    /// device has TXM/SPTM (nil when it can't tell), whether it already has a
    /// developer disk image mounted (nil without a pairing file or when the
    /// tunnel doesn't answer) and what the disk image cache holds.
    struct HelperStatus {
        let txmPresent: Bool?
        let ddiMounted: Bool?
        let ddiFiles: Int
        let ddiBytes: Int64
    }

    /// Asks the helper for its status. Blocking: call off the main thread.
    static func helperStatusBlocking(timeout: TimeInterval = 20) -> HelperStatus? {
        var request: [AnyHashable: Any] = ["op": "status"]
        // With the pairing file the helper can also ask the iPhone whether it
        // already has a developer disk image; a quick tunnel check comes first.
        if let pairing = pairingData { request["pairing"] = pairing }
        if let port = UserDefaults.standard.object(forKey: portKey) as? Int, port > 0, port <= 65535 {
            request["port"] = port
        }
        var error: NSError?
        guard let reply = LCJITHelperRun(request, timeout, &error) else { return nil }
        let txm = reply["txm"] as? Bool
        let mounted = reply["ddiMounted"] as? Bool
        let files = (reply["ddiFiles"] as? NSNumber)?.intValue ?? 0
        let bytes = (reply["ddiBytes"] as? NSNumber)?.int64Value ?? 0
        return HelperStatus(txmPresent: txm, ddiMounted: mounted, ddiFiles: files, ddiBytes: bytes)
    }

    /// Asks the helper to forget the cached developer disk image files
    /// (StikJIT.resetCachedDDI); the next preparation downloads them again.
    /// Blocking: call off the main thread.
    static func resetDDICacheBlocking(timeout: TimeInterval = 30) -> (ok: Bool, summary: String) {
        var error: NSError?
        guard let reply = LCJITHelperRun(["op": "resetddi"], timeout, &error) else {
            return (false, error?.localizedDescription ?? "The JIT helper did not answer.")
        }
        let ok = (reply["ok"] as? Bool) ?? false
        return (ok, (reply["summary"] as? String) ?? "")
    }

    /// The arm64 `brk #imm16` instructions of the two bundled scripts
    /// (0xD4200000 | imm16 << 5), little endian as they sit in the binary:
    /// `brk #0xf00d` and `brk #0x69`.
    private static let universalBreakpoint: [UInt8] = [0xA0, 0x01, 0x3E, 0xD4]
    private static let legacyBreakpoint: [UInt8] = [0x20, 0x0D, 0x20, 0xD4]

    /// Which bundled script a guest app expects, read from its code: an app
    /// with `brk #0xf00d` (its `brk #0x69` probe does not count) wants
    /// universal.js; one that only has `brk #0x69` wants legacy.js. The main
    /// executable first, then the dylibs and frameworks beside it. nil when
    /// neither instruction is there.
    static func detectedScriptKind(appBundlePath: String?) -> String? {
        guard let bundlePath = appBundlePath else { return nil }
        let fm = FileManager.default
        let bundle = URL(fileURLWithPath: bundlePath)
        var files: [URL] = []
        if let info = NSDictionary(contentsOf: bundle.appendingPathComponent("Info.plist")),
           let executable = info["CFBundleExecutable"] as? String {
            files.append(bundle.appendingPathComponent(executable))
        }
        if let frameworks = try? fm.contentsOfDirectory(at: bundle.appendingPathComponent("Frameworks"), includingPropertiesForKeys: nil) {
            for item in frameworks {
                if item.pathExtension == "framework" {
                    files.append(item.appendingPathComponent(item.deletingPathExtension().lastPathComponent))
                } else if item.pathExtension == "dylib" {
                    files.append(item)
                }
            }
        }
        let universal = Data(universalBreakpoint)
        let legacy = Data(legacyBreakpoint)
        var sawLegacy = false
        for (index, url) in files.enumerated() {
            guard let data = try? Data(contentsOf: url, options: .alwaysMapped) else { continue }
            if data.range(of: universal) != nil { return "universal" }
            if data.range(of: legacy) != nil {
                // The main executable decides on its own: its `brk #0x69`
                // means legacy, whatever an embedded framework holds.
                if index == 0 { return "legacy" }
                sawLegacy = true
            }
        }
        return sawLegacy ? "legacy" : nil
    }

    /// The "script" string the helper takes: the app's own script (base64 of
    /// its text, as jitLaunchScriptJs keeps it) when there is one; else the
    /// default picked in Settings > JIT -- "auto" (nothing stored): the app's
    /// code decides (detectedScriptKind, universal when it can't tell), or
    /// "universal" / "legacy" as the user forced.
    static func scriptPayload(perAppBase64: String?, appBundlePath: String? = nil) -> String {
        if let base64 = perAppBase64, !base64.isEmpty { return "js:" + base64 }
        let kind = LCUtils.appGroupUserDefault.string(forKey: scriptKindKey) ?? "auto"
        switch kind {
        case "universal": return "universal"
        case "legacy": return "legacy"
        default: return detectedScriptKind(appBundlePath: appBundlePath) ?? "universal"
        }
    }

    /// Multitask: the guest runs in LiveProcess.appex. Checks what the helper
    /// needs, then sets the app group flags LiveProcess waits on (LCBootstrap.m)
    /// while LiveContainer (this process) starts the helper to attach to its
    /// pid (`jitLaunch(withPID:)`). Throws a String (Error) on what's missing.
    static func prepareMultitask(script: String?, appBundlePath: String? = nil) async throws {
        guard hostHasGetTaskAllow else {
            throw "lc.jit.builtin.noGetTaskAllow".loc
        }
        guard hasPairing else {
            throw "lc.jit.builtin.needPairing".loc
        }
        switch await probeTunnel() {
        case .up:
            break
        case .localNetworkDenied:
            throw "lc.jit.builtin.localNetworkMsg".loc
        case .down:
            throw "lc.jit.builtin.vpnOffMsg".loc
        }
        let payload = scriptPayload(perAppBase64: script, appBundlePath: appBundlePath)
        let defaults = LCUtils.appGroupUserDefault
        defaults.set(payload, forKey: sharedScriptKey)
        defaults.set(true, forKey: sharedPendingKey)
        // A copy in this process's own defaults as well: AppSceneViewController
        // hands it to LiveProcess in the extension request, so the wait works
        // even if the app group isn't shared by the signing.
        UserDefaults.standard.set(payload, forKey: sharedScriptKey)
        UserDefaults.standard.set(true, forKey: sharedPendingKey)
    }

    /// LiveProcess is no longer waited for: the helper failed to start.
    static func cancelMultitask() {
        let defaults = LCUtils.appGroupUserDefault
        defaults.removeObject(forKey: sharedPendingKey)
        defaults.removeObject(forKey: sharedScriptKey)
        UserDefaults.standard.removeObject(forKey: sharedPendingKey)
        UserDefaults.standard.removeObject(forKey: sharedScriptKey)
    }
}
