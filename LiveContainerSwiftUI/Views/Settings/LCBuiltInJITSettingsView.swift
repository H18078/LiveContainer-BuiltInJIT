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
    @AppStorage("LCBuiltInJITScriptKind", store: LCUtils.appGroupUserDefault) private var scriptKind = "universal"

    @State private var pairingImported = false
    @State private var importing = false
    @State private var confirmRemove = false

    @State private var tunnel: LCBuiltInJIT.Tunnel? = nil
    @State private var checkingTunnel = false

    @State private var preparing = false
    /// nil until the helper answered this launch: not prepared yet.
    @State private var prepared: Bool? = nil
    @State private var preparedText = ""

    @State private var errorMessage = ""
    @State private var errorShown = false

    /// What LiveContainer's last classic launch with the built-in enabler logged
    /// (LCBootstrap.m: the low hole and the debugger), shown at the bottom.
    @State private var launchDiag: [String] = []

    var body: some View {
        Form {
            Section {
                statusRow(ok: pairingImported, title: "Pairing File",
                          value: pairingImported ? "Imported" : "Not Imported")
                Button(pairingImported ? "Replace Pairing File…" : "Import Pairing File…") {
                    importing = true
                }
            } footer: {
                Text("A pairing file for this iPhone: StikDebug's, or one made with idevice_pair on a computer. It stays in LiveContainer's own container.")
            }

            if pairingImported {
                Section {
                    Button(role: .destructive) {
                        confirmRemove = true
                    } label: {
                        Text("Remove Pairing File")
                    }
                }
            }

            Section {
                statusRow(ok: tunnelStatus.ok, unknown: tunnelStatus.unknown,
                          title: "LocalDevVPN", value: tunnelStatus.text)
                Button {
                    Task { await checkTunnel() }
                } label: {
                    HStack {
                        Text("Check Connection")
                        Spacer()
                        if checkingTunnel { ProgressView() }
                    }
                }
                .disabled(checkingTunnel)
                Button("Open LocalDevVPN") {
                    LCBuiltInJIT.connectLocalDevVPN()
                }
            } header: {
                Text("LocalDevVPN")
            } footer: {
                Text("Built-in StikJIT reaches this iPhone's debugging service through LocalDevVPN's tunnel. Connect it, and allow Local Network access for LiveContainer.")
            }

            Section {
                statusRow(ok: prepared == true, unknown: prepared == nil,
                          title: "Developer Disk Image", value: preparedValue)
                Button {
                    prepare()
                } label: {
                    HStack {
                        Text(preparing ? "Preparing…" : (prepared == true ? "Prepare Again" : "Prepare JIT"))
                        Spacer()
                        if preparing { ProgressView() }
                    }
                }
                .disabled(preparing || !pairingImported)
            } header: {
                Text("Developer Disk Image")
            } footer: {
                if prepared == true && !preparedText.isEmpty {
                    Text("Apple's developer disk image is ready (\(preparedText)). iOS forgets it at each restart: prepare it again then, if JIT doesn't attach.")
                } else {
                    Text("Apple's developer disk image, downloaded and installed by the helper the first time. iOS forgets it at each restart.")
                }
            }

            Section {
                Picker("Default Script", selection: $scriptKind) {
                    Text("Universal — brk #0xf00d").tag("universal")
                    Text("Legacy — brk #0x69").tag("legacy")
                }
            } header: {
                Text("JIT Script")
            } footer: {
                Text("The script apps without one of their own get. Universal is for apps that ask for JIT with brk #0xf00d — most emulators and games; Legacy for apps that use brk #0x69 — crate, UTM and others. A script picked in an app's settings is used instead. Universal scripts answer the app for its whole run: keep LiveContainer in the foreground.")
            }

            if !launchDiag.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(Array(launchDiag.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.footnote.monospaced())
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 2)
                } header: {
                    Text("Last Classic Launch")
                } footer: {
                    Text("What the last classic launch with this enabler logged: the low hole (for apps that ask for a big executable region) and the debugger.")
                }
            }
        }
        .navigationTitle("Built-in StikJIT")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            pairingImported = LCBuiltInJIT.hasPairing
            launchDiag = (UserDefaults.standard.array(forKey: "LCBuiltInJITDiag") as? [String]) ?? []
        }
        .task {
            await checkTunnel()
        }
        .betterFileImporter(isPresented: $importing, types: [.data], multiple: false, callback: { fileUrls in
            guard let url = fileUrls.first else { return }
            do {
                try LCBuiltInJIT.importPairing(from: url)
                pairingImported = true
            } catch {
                showError(error.localizedDescription)
            }
        }, onDismiss: {
            importing = false
        })
        .confirmationDialog("Remove Pairing File?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove Pairing File", role: .destructive) {
                LCBuiltInJIT.removePairing()
                pairingImported = false
                prepared = nil
                preparedText = ""
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The helper needs a pairing file before it can attach again.")
        }
        .alert("Error", isPresented: $errorShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    // MARK: - Rows

    private func statusRow(ok: Bool, unknown: Bool = false, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: unknown ? "circle" : (ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill"))
                .foregroundColor(unknown ? Color.secondary : (ok ? Color.green : Color.orange))
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var tunnelStatus: (ok: Bool, unknown: Bool, text: String) {
        if checkingTunnel && tunnel == nil { return (false, true, "Checking…") }
        if let tunnel = tunnel {
            switch tunnel {
            case .up: return (true, false, "Connected")
            case .localNetworkDenied: return (false, false, "Local Network Off")
            case .down: return (false, false, "Not Connected")
            }
        }
        return (false, true, "Not Checked")
    }

    private var preparedValue: String {
        if preparing { return "Preparing…" }
        return prepared == true ? "Ready" : "Not Prepared"
    }

    // MARK: - Actions

    @MainActor
    private func checkTunnel() async {
        if checkingTunnel { return }
        checkingTunnel = true
        tunnel = await LCBuiltInJIT.probeTunnel()
        checkingTunnel = false
    }

    private func prepare() {
        guard !preparing, pairingImported else { return }
        preparing = true
        preparedText = ""
        DispatchQueue.global(qos: .userInitiated).async {
            let result = LCBuiltInJIT.prepareBlocking(timeout: 600)
            DispatchQueue.main.async {
                preparing = false
                if result.ok {
                    prepared = true
                    preparedText = result.summary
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
