// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Built-in StikJIT, phase 1: the Settings-side glue.
//
// The helper (LCJITHelper.appex) attaches a debugger to LiveContainer through
// StikJIT, which reaches this iPhone's own Remote Pairing service through
// LocalDevVPN's loopback tunnel (10.7.0.1:49152). It needs a pairing file: the
// one imported here (StikDebug's, or one made with idevice_pair) is kept in
// LiveContainer's own container at LCJITPairingPath() and handed to the helper
// with each request.

import Foundation
import Network
import UIKit

enum LCBuiltInJIT {
    /// Set in Settings before LiveContainer restarts into the guest; read and
    /// cleared by LiveContainerMain (LCBootstrap.m) just before invokeAppMain.
    static let pendingKey = "LCBuiltInJIT"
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

    static func tunnelDescription() async -> String {
        switch await probeTunnel() {
        case .up: return "Connected"
        case .localNetworkDenied: return "Local Network access is off"
        case .down: return "Not connected"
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
            return (false, "Import a pairing file first.", [])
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
}
