// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.
//
// Settings > JIT > Built-in StikJIT: the pairing file, LocalDevVPN, Apple's
// developer disk image and the default JIT script, one section each, with a
// status icon like the rest of iOS Settings.

import SwiftUI
import UniformTypeIdentifiers

struct LCBuiltInJITSettingsView: View {
    /// "auto" (nothing stored): the app's own code decides (universal or legacy).
    @AppStorage("LCBuiltInJITScriptKind", store: LCUtils.appGroupUserDefault) private var scriptKind = "auto"

    @State private var pairingImported = false
    @State private var importing = false
    @State private var confirmRemove = false

    @State private var tunnel: LCBuiltInJIT.Tunnel? = nil
    @State private var checkingTunnel = false

    @State private var preparing = false
    /// nil until the helper answered this launch: not prepared yet.
    @State private var prepared: Bool? = nil
    @State private var preparedText = ""

    /// From the helper's "status" op: TXM/SPTM and whether the iPhone already
    /// has a developer disk image (nil = unknown when answered, before the
    /// first answer statusLoaded is false), and the disk image cache.
    @State private var statusLoaded = false
    @State private var txmPresent: Bool? = nil
    @State private var ddiMounted: Bool? = nil
    @State private var ddiFiles = 0
    @State private var ddiBytes: Int64 = 0
    @State private var resetting = false

    @State private var errorMessage = ""
    @State private var errorShown = false

    /// What LiveContainer's last classic launch with the built-in enabler logged
    /// (LCBootstrap.m: the low hole and the debugger), shown at the bottom.
    @State private var launchDiag: [String] = []

    var body: some View {
        NavigationStack {
            LCPage(spacing: LCTheme.s6) {
                LCSection(title: "lc.jit.builtin.pairing".loc, footer: "lc.jit.builtin.pairingFooter".loc) {
                    LCRowGroup {
                        statusRow(ok: pairingImported, title: "lc.jit.builtin.pairing".loc,
                                  value: pairingImported ? "lc.jit.builtin.imported".loc : "lc.jit.builtin.notImported".loc)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            importing = true
                        } label: {
                            LCRow(
                                title: pairingImported ? "lc.jit.builtin.replacePairing".loc : "lc.jit.builtin.importPairing".loc,
                                systemImage: "doc.badge.plus"
                            )
                        }
                        .buttonStyle(.plain)
                        if pairingImported {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button(role: .destructive) {
                                confirmRemove = true
                            } label: {
                                LCRow(title: "lc.jit.builtin.removePairing".loc, systemImage: "trash", iconTint: LCTheme.destructive)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LCSection(title: "lc.jit.builtin.vpn".loc, footer: "lc.jit.builtin.vpnFooter".loc) {
                    LCRowGroup {
                        statusRow(ok: tunnelStatus.ok, unknown: tunnelStatus.unknown,
                                  title: "lc.jit.builtin.vpn".loc, value: tunnelStatus.text)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            Task { await checkTunnel() }
                        } label: {
                            LCRow(title: "lc.jit.builtin.checkConnection".loc, systemImage: "arrow.clockwise") {
                                if checkingTunnel { ProgressView() }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(checkingTunnel)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            LCBuiltInJIT.connectLocalDevVPN()
                        } label: {
                            LCRow(title: "lc.jit.builtin.openVPN".loc, systemImage: "arrow.up.forward.app")
                        }
                        .buttonStyle(.plain)
                    }
                }

                LCSection(title: "lc.jit.builtin.ddi".loc, footer: ddiFooterText) {
                    LCRowGroup {
                        statusRow(ok: txmPresent == true, unknown: txmPresent != true,
                                  title: "lc.jit.builtin.txm".loc, value: txmText)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        statusRow(ok: ddiMounted == true, unknown: ddiMounted != true,
                                  title: "lc.jit.builtin.ddi".loc, value: ddiStateText)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        statusRow(ok: ddiFiles > 0, unknown: ddiFiles == 0,
                                  title: "lc.jit.builtin.ddiCache".loc, value: cacheText)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            prepare()
                        } label: {
                            LCRow(
                                title: preparing ? "lc.jit.builtin.preparing".loc : (prepared == true ? "lc.jit.builtin.prepareAgain".loc : "lc.jit.builtin.prepare".loc),
                                systemImage: "bolt.fill"
                            ) {
                                if preparing { ProgressView() }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(preparing || resetting || !pairingImported)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            resetDDI()
                        } label: {
                            LCRow(title: "lc.jit.builtin.resetDDI".loc, systemImage: "arrow.counterclockwise", iconTint: LCTheme.secondaryLabel) {
                                if resetting { ProgressView() }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(preparing || resetting || ddiFiles == 0)
                    }
                }

                LCSection(title: "lc.jit.builtin.script".loc, footer: "lc.jit.builtin.scriptFooter".loc) {
                    SelectMenu(
                        "lc.jit.builtin.defaultScript".loc,
                        selection: $scriptKind,
                        options: ["auto", "universal", "legacy"],
                        label: { kind in
                            switch kind {
                            case "universal": return "lc.jit.builtin.scriptUniversal".loc
                            case "legacy": return "lc.jit.builtin.scriptLegacy".loc
                            default: return "lc.jit.builtin.scriptAuto".loc
                            }
                        }
                    )
                    .zIndex(2)
                }
                .zIndex(2)

                if !launchDiag.isEmpty {
                    LCSection(title: "lc.jit.builtin.lastLaunch".loc, footer: "lc.jit.builtin.lastLaunchFooter".loc) {
                        LCCard {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(Array(launchDiag.enumerated()), id: \.offset) { _, line in
                                    Text(line)
                                        .font(.footnote.monospaced())
                                        .foregroundStyle(LCTheme.secondaryLabel)
                                        .textSelection(.enabled)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("lc.jit.builtin.title".loc)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear {
            pairingImported = LCBuiltInJIT.hasPairing
            launchDiag = (UserDefaults.standard.array(forKey: "LCBuiltInJITDiag") as? [String]) ?? []
        }
        .task {
            await checkTunnel()
            refreshStatus()
        }
        .betterFileImporter(isPresented: $importing, types: [.data], multiple: false, callback: { fileUrls in
            guard let url = fileUrls.first else { return }
            do {
                try LCBuiltInJIT.importPairing(from: url)
                pairingImported = true
                // A different pairing file: whatever was prepared for the old
                // one no longer counts.
                prepared = nil
                preparedText = ""
            } catch {
                showError(error.localizedDescription)
            }
        }, onDismiss: {
            importing = false
        })
        .confirmationDialog("lc.jit.builtin.removeTitle".loc, isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("lc.jit.builtin.removePairing".loc, role: .destructive) {
                LCBuiltInJIT.removePairing()
                pairingImported = false
                prepared = nil
                preparedText = ""
            }
            Button("lc.common.cancel".loc, role: .cancel) {}
        } message: {
            Text("lc.jit.builtin.removeMsg".loc)
        }
        .alert("lc.common.error".loc, isPresented: $errorShown) {
            Button("lc.common.ok".loc, role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    // MARK: - Rows

    private func statusRow(ok: Bool, unknown: Bool = false, title: String, value: String) -> some View {
        LCRow(title: title) {
            HStack(spacing: LCTheme.s2) {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Image(systemName: unknown ? "circle" : (ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"))
                    .foregroundStyle(unknown ? LCTheme.tertiaryLabel : (ok ? LCTheme.success : LCTheme.warning))
            }
        }
    }

    private var tunnelStatus: (ok: Bool, unknown: Bool, text: String) {
        if checkingTunnel && tunnel == nil { return (false, true, "lc.jit.builtin.checking".loc) }
        if let tunnel = tunnel {
            switch tunnel {
            case .up: return (true, false, "lc.jit.builtin.connected".loc)
            case .localNetworkDenied: return (false, false, "lc.jit.builtin.localNetworkOff".loc)
            case .down: return (false, false, "lc.jit.builtin.notConnected".loc)
            }
        }
        return (false, true, "lc.jit.builtin.notChecked".loc)
    }

    private var ddiStateText: String {
        if preparing { return "lc.jit.builtin.preparing".loc }
        guard statusLoaded else { return "lc.jit.builtin.checking".loc }
        guard let ddiMounted else { return "lc.jit.builtin.unknown".loc }
        return ddiMounted ? "lc.jit.builtin.mounted".loc : "lc.jit.builtin.notMounted".loc
    }

    private var cacheSizeText: String {
        ByteCountFormatter.string(fromByteCount: ddiBytes, countStyle: .file)
    }

    private var ddiFooterText: String {
        if prepared == true && !preparedText.isEmpty {
            return "lc.jit.builtin.ddiReady %@".localizeWithFormat(preparedText)
        }
        if ddiFiles > 0 {
            return "lc.jit.builtin.cacheFooter %@".localizeWithFormat(cacheSizeText)
        }
        if ddiMounted == true {
            return "lc.jit.builtin.ddiMountedFooter".loc
        }
        return "lc.jit.builtin.ddiFooter".loc
    }

    private var txmText: String {
        guard statusLoaded else { return "lc.jit.builtin.checking".loc }
        guard let txmPresent else { return "lc.jit.builtin.txmUnknown".loc }
        return txmPresent ? "lc.jit.builtin.txmPresent".loc : "lc.jit.builtin.txmNotPresent".loc
    }

    private var cacheText: String {
        guard statusLoaded else { return "lc.jit.builtin.checking".loc }
        guard ddiFiles > 0 else { return "lc.jit.builtin.cacheNone".loc }
        return "lc.jit.builtin.cacheValue %@".localizeWithFormat(cacheSizeText)
    }

    // MARK: - Actions

    @MainActor
    private func checkTunnel() async {
        if checkingTunnel { return }
        checkingTunnel = true
        tunnel = await LCBuiltInJIT.probeTunnel()
        checkingTunnel = false
    }

    /// The helper's "status": TXM/SPTM and the developer disk image cache.
    private func refreshStatus() {
        // The helper call blocks (it waits for the app extension), so it runs
        // off the main actor.
        Task.detached(priority: .userInitiated) {
            let status = LCBuiltInJIT.helperStatusBlocking()
            await MainActor.run {
                statusLoaded = true
                txmPresent = status?.txmPresent
                ddiMounted = status?.ddiMounted
                ddiFiles = status?.ddiFiles ?? 0
                ddiBytes = status?.ddiBytes ?? 0
            }
        }
    }

    private func resetDDI() {
        guard !resetting, !preparing else { return }
        resetting = true
        Task.detached(priority: .userInitiated) {
            let result = LCBuiltInJIT.resetDDICacheBlocking()
            await MainActor.run {
                resetting = false
                if result.ok {
                    prepared = nil
                    preparedText = ""
                    refreshStatus()
                } else {
                    showError(result.summary.isEmpty ? "lc.jit.builtin.resetDDI".loc : result.summary)
                }
            }
        }
    }

    private func prepare() {
        guard !preparing, pairingImported else { return }
        guard LCBuiltInJIT.hostHasGetTaskAllow else {
            showError("lc.jit.builtin.noGetTaskAllow".loc)
            return
        }
        preparing = true
        preparedText = ""
        Task.detached(priority: .userInitiated) {
            let result = LCBuiltInJIT.prepareBlocking(timeout: 600)
            await MainActor.run {
                preparing = false
                if result.ok {
                    prepared = true
                    preparedText = result.summary
                    refreshStatus()
                } else {
                    prepared = false
                    preparedText = ""
                    showError(result.summary)
                }
            }
        }
    }

    private func showError(_ message: String) {
        errorMessage = message
        errorShown = true
    }
}
