// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// LiveContainer's built-in StikJIT enabler (see LCJITHelperLauncher.m in
// LiveContainer/ and LCBuiltInJIT.swift in LiveContainerSwiftUI/).
//
// The helper is a second process that attaches a debugger to the guest's
// process: LiveContainer's own (classic mode) or LiveProcess.appex (multitask).
// LiveContainer cannot do it itself: attaching stops every thread of the
// process being attached to, the one talking to the debugger included.
//
// A classic app extension on Apple's AR viewer point with a FALSEPREDICATE
// activation rule, so nothing but LiveContainer starts it (LiveContainer begins
// a request with NSExtension's private calls). One request, one reply, each the
// item's userInfo:
//
//   in:  "op": "enable" (the default) or "prepare"; "pairing", the pairing
//        file's bytes; "port", the Remote Pairing service's port, when
//        LiveContainer has found it (otherwise StikJIT looks for it itself);
//        for enable, "pid", the process to attach to, and "script":
//          "universal"  StikJIT's universal.js (`brk #0xf00d`; stays attached
//                       until the app detaches or quits, answering every
//                       region it asks for)
//          "legacy"     StikJIT's legacy.js (`brk #0x69`; one region, detaches)
//          "js:<base64>" the app's own script (its jitLaunchScriptJs)
//   out: "ok", "summary", and "log", this helper's lines
//
// "prepare" only readies the device (reaches it through LocalDevVPN's tunnel,
// mounts Apple's developer disk image), for the Set Up rows in Settings;
// "enable" does that too, then attaches and runs the script. The reply comes
// once the script has ended (or with what went wrong): for universal.js only
// when the app detaches or quits, so the request stays open meanwhile.
//
// StikJIT (MPL-2.0, Frameworks/StikJIT.xcframework, device builds only, iOS
// 17.4+) does the work: through LocalDevVPN's tunnel it mounts the developer
// disk image when needed, attaches, and runs the script.

import Foundation
#if canImport(StikJIT)
import StikJIT
#endif

@objc(LCJITHelper)
final class LCJITHelper: NSObject, NSExtensionRequestHandling {
    /// StikJIT's calls block and must run in order, one at a time.
    private static let queue = DispatchQueue(label: "com.kdt.livecontainer.jithelper")

    func beginRequest(with context: NSExtensionContext) {
        let request = (context.inputItems.first as? NSExtensionItem)?.userInfo ?? [:]
        Self.queue.async {
            var lines: [String] = []
            var reply: [String: Any] = [:]
            do {
                let log: (String) -> Void = { lines.append($0) }
                switch request["op"] as? String ?? "enable" {
                case "prepare": reply["summary"] = try Self.prepare(request, log: log)
                default: reply["summary"] = try Self.enable(request, log: log)
                }
                reply["ok"] = true
            } catch {
                reply["ok"] = false
                reply["summary"] = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            }
            reply["log"] = lines
            let item = NSExtensionItem()
            item.userInfo = reply
            context.completeRequest(returningItems: [item], completionHandler: nil)
        }
    }

    private static func enable(_ request: [AnyHashable: Any], log: @escaping (String) -> Void) throws -> String {
        guard let pid = request["pid"] as? Int, pid > 0 else { throw LCJITHelperError("no pid to attach to") }
        let scriptName = request["script"] as? String ?? "universal"
        #if canImport(StikJIT)
        let chosen = try script(named: scriptName)
        return try withPairingFile(request) { pairingURL in
            let started = Date.now
            log("attaching to \(pid) with \(scriptName)")
            try StikJIT.enableJIT(
                targetPID: Int32(pid),
                pairingFile: pairingURL,
                ddiPaths: ddiPaths,
                configuration: configuration(request, log: log),
                script: chosen,
                preparationProgress: { stage in log("prepare: \(stage)") },
                progress: { line in log(line) })
            return String(format: "attached, script ended after %.1f s", Date.now.timeIntervalSince(started))
        }
        #else
        throw LCJITHelperError("this helper was built without StikJIT (Simulator builds have none)")
        #endif
    }

    #if canImport(StikJIT)
    /// "universal" and "legacy" name StikJIT's bundled scripts; "js:<base64>"
    /// is the app's own script, base64 of its text (LiveContainer keeps it as
    /// jitLaunchScriptJs, the file picked in the app's settings).
    private static func script(named name: String) throws -> StikJIT.Script {
        switch name {
        case "universal": return .universal
        case "legacy": return .legacy
        default:
            if name.hasPrefix("js:") {
                let encoded = String(name.dropFirst(3))
                guard !encoded.isEmpty else { throw LCJITHelperError("the app's JIT script is empty") }
                return .customBase64(encoded)
            }
            throw LCJITHelperError("unknown script \"\(name)\"")
        }
    }
    #endif

    private static func prepare(_ request: [AnyHashable: Any], log: @escaping (String) -> Void) throws -> String {
        #if canImport(StikJIT)
        return try withPairingFile(request) { pairingURL in
            let readiness = StikJIT.prepareDevice(pairingFile: pairingURL, paths: ddiPaths,
                                                  configuration: configuration(request, log: log)) { stage in
                log("prepare: \(stage)")
            }
            switch readiness {
            case .ready(let security):
                let txm = security.isTXMPresent.map { $0 ? "TXM present" : "no TXM" } ?? "TXM unknown"
                return "ready, \(txm)"
            case .unreachable(let reason):
                throw LCJITHelperError("couldn't reach this iPhone through LocalDevVPN: \(reason)")
            case .preparationFailed(let reason):
                throw LCJITHelperError(reason)
            @unknown default:
                throw LCJITHelperError("StikJIT gave an answer this helper doesn't know")
            }
        }
        #else
        throw LCJITHelperError("this helper was built without StikJIT (Simulator builds have none)")
        #endif
    }

    #if canImport(StikJIT)
    /// LocalDevVPN's address with the port LiveContainer found, when it found
    /// one; otherwise StikJIT's own: it looks, and falls back to 49152.
    private static func configuration(_ request: [AnyHashable: Any], log: (String) -> Void) -> StikJIT.Configuration {
        guard let port = request["port"] as? Int, let rsdPort = UInt16(exactly: port), rsdPort > 0 else {
            return .default
        }
        log("Remote Pairing port \(rsdPort), from LiveContainer")
        return StikJIT.Configuration(rsdPort: rsdPort, automaticallyDiscoverRSDPort: false)
    }

    /// The developer disk image, downloaded once and kept here between requests.
    private static var ddiPaths: DDIPaths {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        return DDIPaths.default(in: library.appendingPathComponent("StikJIT"))
    }
    #endif

    /// StikJIT reads the pairing file from disk: a file of this process's own,
    /// gone again as soon as `body` is done. Never logged.
    private static func withPairingFile<T>(_ request: [AnyHashable: Any], _ body: (URL) throws -> T) throws -> T {
        guard let pairing = request["pairing"] as? Data, !pairing.isEmpty else { throw LCJITHelperError("no pairing file") }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".plist")
        try pairing.write(to: url, options: [.atomic, .completeFileProtection])
        defer { try? FileManager.default.removeItem(at: url) }
        return try body(url)
    }
}

struct LCJITHelperError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}
