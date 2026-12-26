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
//   in:  "op": "enable" (the default), "prepare", "resetddi" (removes the
//        cached developer disk image files) or "status" (TXM/SPTM presence,
//        whether the iPhone already has the disk image, and the cache's file
//        count and size, for Settings); "pairing", the pairing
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
import Network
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
                case "resetddi": reply["summary"] = try Self.resetDDI(log: log)
                case "status":
                    let status = Self.status(request, log: log)
                    reply["summary"] = status.summary
                    reply.merge(status.fields) { _, new in new }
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
        let chosen = try script(named: scriptName, flag: flagAddress(request), log: log)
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
    private static func script(named name: String, flag: UInt64?, log: (String) -> Void) throws -> StikJIT.Script {
        switch name {
        case "universal":
            // LiveContainer (classic launch) holds a low hole for an app that
            // asks debugserver for its big `_M` region, and leaves the flag's
            // address in the request. universal.js as bundled, plus one line in
            // its `brk #0x69` handler: the app's attach probe writes 1 there
            // (GDB `M`), and LiveContainer then lets the hole go -- right
            // before the app sends `brk #0xf00d`, where the script asks `_M`.
            if let flag, let hooked = universalWithLowHoleFlag(flag) {
                log(String(format: "universal.js, writing the low hole flag at 0x%llx on brk #0x69", flag))
                // .customBase64 takes the script base64-encoded (StikJIT decodes it
                // before running it): "the provided script data is not valid base64"
                // without this.
                return .customBase64(Data(hooked.utf8).base64EncodedString())
            }
            return .universal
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

    /// "flag" in the request: where LiveContainer put its flag.
    private static func flagAddress(_ request: [AnyHashable: Any]) -> UInt64? {
        guard let number = request["flag"] as? NSNumber else { return nil }
        let value = number.uint64Value
        return value > 0x10000 ? value : nil
    }

    /// StikJIT's bundled universal.js with `send_command("M<flag>,1:01")` added
    /// to JIT26HandleBrk0x69. Nil when the script can't be found or has changed
    /// (the caller then runs the stock universal script).
    private static func universalWithLowHoleFlag(_ flag: UInt64) -> String? {
        let bundle = Bundle(identifier: "com.stik.StikJIT") ?? Bundle.allFrameworks.first { $0.bundleIdentifier == "com.stik.StikJIT" }
        guard let url = bundle?.url(forResource: "universal", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let anchor = "let putX0Response = send_command(`P0=E0000069;thread:${tid};`);"
        guard source.contains(anchor) else { return nil }
        let write = String(format: "send_command(`M%llx,1:01`);\n    ", flag)
        return source.replacingOccurrences(of: anchor, with: write + anchor)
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
                // Settings shows this in its "ready (%@)" line, next to TXM / SPTM.
                return security.isTXMPresent.map { $0 ? "TXM present" : "no TXM" } ?? "TXM unknown"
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

    /// Settings > JIT asks this when it opens (op "status"): whether the device
    /// has TXM/SPTM (nil when StikJIT can't tell), whether it already has a
    /// developer disk image (nil when it can't be asked: no pairing file, or
    /// the tunnel doesn't answer), and what the cache holds (how many of its
    /// five files are there, and their size).
    private struct HelperStatus {
        var summary: String
        var fields: [String: Any] = [:]
    }

    private static func status(_ request: [AnyHashable: Any], log: (String) -> Void) -> HelperStatus {
        var status = HelperStatus(summary: "status")
        #if canImport(StikJIT)
        if let txm = StikJIT.isTXMPresent {
            status.fields["txm"] = txm
        }
        let paths = ddiPaths
        var files = 0
        var bytes: Int64 = 0
        for path in [paths.imagePath, paths.trustcachePath, paths.manifestPath, paths.cryptexInfoPath, paths.rootHashPath] {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                  let size = attributes[.size] as? NSNumber,
                  size.int64Value > 0 else { continue }
            files += 1
            bytes += size.int64Value
        }
        status.fields["ddiFiles"] = files
        status.fields["ddiBytes"] = bytes
        var mountedText = "unknown"
        if let pairing = request["pairing"] as? Data, !pairing.isEmpty {
            // The cache stays empty when the iPhone already has the image:
            // StikJIT downloads one only then. Only ask when the tunnel
            // answers, so a disconnected LocalDevVPN can't stall Settings.
            var config = configuration(request, log: log)
            if request["port"] == nil {
                // No port from LiveContainer: don't let StikJIT search for one
                // here, a status check should stay quick.
                config = StikJIT.Configuration(rsdPort: config.rsdPort, automaticallyDiscoverRSDPort: false)
            }
            if endpointAnswers(host: config.deviceAddress, port: config.rsdPort) {
                do {
                    let mounted = try withPairingFile(request) { pairingURL in
                        try StikJIT.isDDIMounted(pairingFile: pairingURL, configuration: config)
                    }
                    status.fields["ddiMounted"] = mounted
                    mountedText = mounted ? "mounted" : "not mounted"
                } catch {
                    log("status: couldn't ask about the developer disk image: \(error.localizedDescription)")
                }
            } else {
                log("status: the tunnel didn't answer, not asking about the developer disk image")
            }
        }
        let txm: String
        if let present = status.fields["txm"] as? Bool {
            txm = present ? "present" : "not present"
        } else {
            txm = "unknown"
        }
        status.summary = "txm \(txm), ddi \(mountedText), ddi cache \(files) file(s), \(bytes) bytes"
        #endif
        return status
    }

    /// Whether something at host:port takes a TCP connection within `timeout`.
    /// The tunnel's address doesn't answer without LocalDevVPN, and StikJIT's
    /// own endpoint check would wait out its own timeout.
    private static func endpointAnswers(host: String, port: UInt16, timeout: TimeInterval = 1.5) -> Bool {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { return false }
        let answer = AnswerBox()
        let semaphore = DispatchSemaphore(value: 0)
        let connection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort, using: .tcp)
        let queue = DispatchQueue(label: "com.kdt.livecontainer.jithelper.endpoint")
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if answer.set(true) { semaphore.signal() }
            case .failed, .waiting:
                if answer.set(false) { semaphore.signal() }
            default:
                break
            }
        }
        connection.start(queue: queue)
        _ = semaphore.wait(timeout: .now() + timeout)
        connection.stateUpdateHandler = nil
        connection.cancel()
        return answer.value
    }

    /// Settings > JIT's Reset Developer Disk Image: removes the cached files
    /// (StikJIT.removeCachedFiles; the next preparation downloads them again).
    private static func resetDDI(log: (String) -> Void) throws -> String {
        #if canImport(StikJIT)
        try StikJIT.resetCachedDDI(at: ddiPaths)
        log("removed the cached developer disk image files")
        return "developer disk image cache removed"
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

/// The first answer a connection's state updates give (the rest are ignored).
final class AnswerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var answered = false
    private var stored = false

    /// True for the caller that got there first.
    func set(_ value: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !answered else { return false }
        answered = true
        stored = value
        return true
    }

    var value: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}
