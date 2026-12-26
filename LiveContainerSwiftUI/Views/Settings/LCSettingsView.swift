//
//  LCSettingsView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Foundation
import SwiftUI
import UserNotifications

enum JITEnablerType : Int, CaseIterable, Identifiable {
    var id: Int { rawValue }
    case SideJITServer = 0
    case StikJIT = 1
    case JITStreamerEBLegacy = 2
    case StikJITLC = 3
    case SideStore = 4
    case StosDebug = 5
    case StosDebugLC = 6
    case builtInStikJIT = 7
    
    var displayName: String {
        switch self {
        case .StikJIT: "StikDebug"
        case .StikJITLC: "StikDebug (Another LiveContainer/Multitask)"
        case .StosDebug: "StosDebug"
        case .StosDebugLC: "StosDebug (Another LiveContainer/Multitask)"
        case .SideStore: "SideStore"
        case .JITStreamerEBLegacy: "JitStreamer-EB (Relaunch)"
        case .SideJITServer: "SideJITServer/JITStreamer 2.0"
        case .builtInStikJIT: "lc.jit.enabler.builtIn".loc
        }
    }
    
    /// Built-in StikJIT links StikJIT, which needs iOS 17.4 or later; the other
    /// enablers are other apps and work wherever LiveContainer does.
    var isAvailable: Bool {
        if self == .builtInStikJIT {
            if #available(iOS 17.4, *) { return true }
            return false
        }
        return true
    }
}

struct LCSettingsView: View {
    @State var errorShow = false
    @State var errorInfo = ""
    @State var successShow = false
    @State var successInfo = ""

    @State private var certificateDataFound = false
    
    @StateObject private var certificateImportAlert = YesNoHelper()
    @StateObject private var certificateImportFromBuiltInSideStoreAlert = YesNoHelper()
    @StateObject private var certificateRemoveAlert = YesNoHelper()
    @StateObject private var certificateImportFileAlert = AlertHelper<URL>()
    @StateObject private var certificateImportPasswordAlert = InputHelper()
    
    @AppStorage("LCFrameShortcutIcons") var frameShortIcon = false
    @AppStorage("LCSwitchAppWithoutAsking") var silentSwitchApp = false
    @AppStorage("LCOpenWebPageWithoutAsking") var silentOpenWebPage = false
    @AppStorage("LCDontSignApp", store: LCUtils.appGroupUserDefault) var dontSignApp = false
    @AppStorage("LCStrictHiding", store: LCUtils.appGroupUserDefault) var strictHiding = false
    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) var dynamicColors = true
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false
    
    @AppStorage("LCSideJITServerAddress", store: LCUtils.appGroupUserDefault) var sideJITServerAddress : String = ""
    @AppStorage("LCDeviceUDID", store: LCUtils.appGroupUserDefault) var deviceUDID: String = ""
    @AppStorage("LCJITEnablerType", store: LCUtils.appGroupUserDefault) var JITEnabler: JITEnablerType = .SideJITServer
    
    @State var store : Store = .Unknown
    
    @AppStorage("LCLoadTweaksToSelf") var injectToLCItelf = false
    @AppStorage("LCIgnoreJITOnLaunch") var ignoreJITOnLaunch = false
    @AppStorage("LCSelected32BitEmulator", store: LCUtils.appGroupUserDefault) var selected32BitEmulator : String = ""
    @AppStorage("LCKeepSelectedWhenQuit") var keepSelectedWhenQuit = false
    @AppStorage("LCWaitForDebugger") var waitForDebugger = false
    @AppStorage("LCSharePrivateDataWithLiveProcess") var sharePrivateDataWithLiveProcess = false
    @AppStorage("BKNoWatchdogs") var disableLiveProcessWatchdog = false
    
    @EnvironmentObject private var sharedModel : SharedModel
    
    @State private var isViewAppeared = false
    
    let storeName = LCUtils.getStoreName()
    
    init() {
        _certificateDataFound = State(initialValue: LCSharedUtils.certificatePassword() != nil)
        _store = State(initialValue: LCUtils.store())
    }
    
    var body: some View {
        NavigationStack {
            LCPage(spacing: LCTheme.s6) {
                // MARK: JIT-Less Mode
                if sharedModel.multiLCStatus != 2 {
                    LCSection(title: "lc.settings.jitLess".loc, footer: "lc.settings.jitLessDesc".loc) {
                        LCRowGroup {
                            Button {
                                Task { await importCertificate() }
                            } label: {
                                LCRow(
                                    title: certificateDataFound ? "lc.settings.removeCertificate".loc : "lc.settings.importCertificate".loc,
                                    systemImage: certificateDataFound ? "xmark.seal.fill" : "checkmark.seal.fill",
                                    iconTint: certificateDataFound ? LCTheme.destructive : LCTheme.accent
                                )
                            }
                            .buttonStyle(.plain)

                            if store == .AltStore || store == .SideStore {
                                LCDivider()
                                Button {
                                    Task { await importCertificateFromSideStore() }
                                } label: {
                                    LCRow(
                                        title: certificateDataFound
                                            ? "lc.settings.refreshCertificateFromStore %@".localizeWithFormat(storeName)
                                            : "lc.settings.importCertificateFromStore %@".localizeWithFormat(storeName),
                                        systemImage: "arrow.triangle.2.circlepath"
                                    )
                                }
                                .buttonStyle(.plain)
                            }

                            LCDivider()
                            LCNavLink(title: "lc.settings.jitlessDiagnose".loc, systemImage: "stethoscope") {
                                LCJITLessDiagnoseView()
                            }
                        }
                    }
                }

                // MARK: Multi LiveContainer
                if (store != .Unknown && store != .ADP) || LCUtils.isAppGroupAltStoreLike() {
                    LCSection(footer: "lc.settings.multiLCDesc".loc) {
                        LCRowGroup {
                            LCNavLink(
                                title: sharedModel.multiLCStatus == 0 ? "lc.settings.multiLC".loc : "lc.settings.multiLCIsSecond".loc,
                                systemImage: "square.on.square"
                            ) {
                                LCMultiLCManagementView()
                            }
                            .disabled(sharedModel.multiLCStatus == 2)

                            if sharedModel.multiLCStatus == 2 {
                                LCDivider()
                                LCNavLink(title: "lc.settings.jitlessDiagnose".loc, systemImage: "stethoscope") {
                                    LCJITLessDiagnoseView()
                                }
                            }
                        }
                    }
                }

                // MARK: Multitask
                LCSection(footer: "lc.settings.multitaskDesc".loc) {
                    LCRowGroup {
                        LCNavLink(title: "lc.appBanner.multitask".loc, systemImage: "macwindow.on.rectangle") {
                            LCMultitaskSettingView()
                        }
                    }
                }

                // MARK: JIT
                LCSection(
                    title: "JIT",
                    footer: JITEnabler == .builtInStikJIT ? "lc.jit.builtin.settingsFooter".loc : "lc.settings.JitDesc".loc
                ) {
                    VStack(spacing: LCTheme.s3) {
                        SelectMenu(
                            "lc.settings.jitEnabler".loc,
                            selection: $JITEnabler,
                            options: JITEnablerType.allCases.filter { $0.isAvailable },
                            label: { $0.displayName }
                        )
                        .zIndex(2)
                        if JITEnabler == .SideJITServer || JITEnabler == .JITStreamerEBLegacy || JITEnabler == .builtInStikJIT {
                            LCRowGroup {
                                if JITEnabler == .SideJITServer || JITEnabler == .JITStreamerEBLegacy {
                                    HStack(spacing: LCTheme.s3) {
                                        Text("lc.settings.JitAddress".loc)
                                            .font(LCFont.rowTitle)
                                            .foregroundStyle(LCTheme.label)
                                        Spacer(minLength: LCTheme.s2)
                                        TextField(JITEnabler == .SideJITServer ? "http://x.x.x.x:8080" : "http://[fd00::]:9172", text: $sideJITServerAddress)
                                            .multilineTextAlignment(.trailing)
                                            .textInputAutocapitalization(.never)
                                            .autocorrectionDisabled()
                                            .keyboardType(.URL)
                                            .font(.subheadline)
                                    }
                                    .padding(.horizontal, LCTheme.cardPadding)
                                    .padding(.vertical, 14)
                                    if JITEnabler == .SideJITServer {
                                        LCDivider(leadingInset: LCTheme.cardPadding)
                                        HStack(spacing: LCTheme.s3) {
                                            Text("lc.settings.JitUDID".loc)
                                                .font(LCFont.rowTitle)
                                                .foregroundStyle(LCTheme.label)
                                            Spacer(minLength: LCTheme.s2)
                                            TextField("", text: $deviceUDID)
                                                .multilineTextAlignment(.trailing)
                                                .textInputAutocapitalization(.never)
                                                .autocorrectionDisabled()
                                                .font(.subheadline)
                                        }
                                        .padding(.horizontal, LCTheme.cardPadding)
                                        .padding(.vertical, 14)
                                    }
                                }
                                if JITEnabler == .builtInStikJIT {
                                    LCNavLink(title: "lc.jit.builtin.settings".loc, systemImage: "bolt.badge.automatic.fill") {
                                        LCBuiltInJITSettingsView()
                                    }
                                }
                            }
                        }
                    }
                    // Above the section's own footer text while the list is open.
                    .zIndex(2)
                }
                .zIndex(3)

                // MARK: 32-bit emulator (only once there is one to pick)
                if !sharedModel.arm32EmuApps.isEmpty {
                    LCSection {
                        LCRowGroup {
                            HStack(spacing: LCTheme.s3) {
                                Text("lc.settings.selected32BitEmulator".loc)
                                    .font(LCFont.rowTitle)
                                    .foregroundStyle(LCTheme.label)
                                Spacer(minLength: LCTheme.s2)
                                Picker("", selection: $selected32BitEmulator) {
                                    Text("lc.common.none".loc).tag("")
                                    ForEach(sharedModel.arm32EmuApps, id: \.self) { app in
                                        Text(app.appInfo.displayName()).tag(app.appInfo.relativeBundlePath ?? "")
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                                .tint(LCTheme.accent)
                            }
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 8)
                        }
                    }
                }

                // MARK: Interface
                LCSection(title: "lc.settings.interface".loc, footer: "lc.settings.dynamicColors.desc".loc) {
                    LCRowGroup {
                        LiquidSwitch("lc.settings.dynamicColors".loc, isOn: $dynamicColors)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                        if #available(iOS 18.0, *) {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("lc.settings.darkModeIcon".loc, isOn: $darkModeIcon)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                        }
                    }
                }

                // MARK: Miscellaneous switches
                LCSection(title: "lc.common.miscellaneous".loc, footer: "lc.settings.FrameIconDesc".loc) {
                    LCRowGroup {
                        LiquidSwitch("lc.settings.FrameIcon".loc, isOn: $frameShortIcon)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }

                LCSection(footer: "lc.settings.silentSwitchAppDesc".loc) {
                    LCRowGroup {
                        LiquidSwitch("lc.settings.silentSwitchApp".loc, isOn: $silentSwitchApp)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }

                LCSection(footer: "lc.settings.silentOpenWebPageDesc".loc) {
                    LCRowGroup {
                        LiquidSwitch("lc.settings.silentOpenWebPage".loc, isOn: $silentOpenWebPage)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }

                if sharedModel.isHiddenAppUnlocked {
                    LCSection(footer: "lc.settings.strictHidingDesc".loc) {
                        LCRowGroup {
                            LiquidSwitch("lc.settings.strictHiding".loc, isOn: $strictHiding)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                        }
                    }
                }

                LCSection(footer: "lc.settings.dontSignDesc".loc) {
                    LCRowGroup {
                        LiquidSwitch("lc.settings.dontSign".loc, isOn: $dontSignApp)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }

                LCRowGroup {
                    Button {
                        clearNotifications()
                    } label: {
                        LCRow(title: "lc.settings.clearNotifications".loc, systemImage: "bell.slash.fill", iconTint: LCTheme.secondaryLabel)
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Storage & data
                LCRowGroup {
                    if sharedModel.multiLCStatus != 2 {
                        LCNavLink(title: "lc.settings.storageManagement".loc, systemImage: "internaldrive.fill") {
                            LCStorageManagementView()
                        }
                        LCDivider()
                    }
                    LCNavLink(title: "lc.settings.dataManagement".loc, systemImage: "folder.fill") {
                        LCDataManagementView()
                    }
                }

                // MARK: About
                LCSection(title: "lc.settings.about".loc, footer: "lc.settings.warning".loc) {
                    LCRowGroup {
                        Button {
                            openGitHub()
                        } label: {
                            LCRow(title: "LiveContainer/LiveContainer", systemImage: "chevron.left.forwardslash.chevron.right") {
                                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                        LCDivider()
                        Button {
                            openTwitter()
                        } label: {
                            LCRow(title: "khanhduytran0", systemImage: "at") {
                                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                        LCDivider()
                        Button {
                            openGitHub2()
                        } label: {
                            LCRow(title: "Huge_Black", systemImage: "chevron.left.forwardslash.chevron.right") {
                                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Text(LCUtils.getVersionInfo())
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.tertiaryLabel)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, LCTheme.s2)
                    .onTapGesture(count: 5) {
                        sharedModel.developerMode = true
                    }

                // MARK: Developer settings
                if sharedModel.developerMode {
                    LCSection(title: "Developer Settings", footer: "lc.settings.injectLCItselfDesc".loc) {
                        LCRowGroup {
                            LiquidSwitch("lc.settings.injectLCItself".loc, isOn: $injectToLCItelf)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("Ignore JIT on Launching App", isOn: $ignoreJITOnLaunch)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("Keep Selected App when Quit", isOn: $keepSelectedWhenQuit)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("Wait For Debugger", isOn: $waitForDebugger)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("Allow Private Data access from LiveProcess", isOn: $sharePrivateDataWithLiveProcess)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("Disable LiveProcess watchdog termination", isOn: $disableLiveProcessWatchdog)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                export()
                            } label: {
                                LCRow(title: "Export Cert", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                exportDyld()
                            } label: {
                                LCRow(title: "Export Dyld", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                Task { await nukeSideStore() }
                            } label: {
                                LCRow(title: "Nuke SideStore", systemImage: "trash", iconTint: LCTheme.destructive)
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                exportMainBundle()
                            } label: {
                                LCRow(title: "Export Main Bundle", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                resetSymbolOffsets()
                            } label: {
                                LCRow(title: "Reset Symbol Offsets", systemImage: "arrow.counterclockwise")
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                presentFLEXOverlay()
                            } label: {
                                LCRow(title: "Show FLEX Overlay", systemImage: "wrench.adjustable")
                            }
                            .buttonStyle(.plain)
                            .disabled(NSClassFromString("FLEXManager") == nil)
                        }
                    }
                }
            }
            .navigationTitle("lc.tabView.settings".loc)
        }
        .alert("lc.common.error".loc, isPresented: $errorShow){
        } message: {
            Text(errorInfo)
        }
        .alert("lc.settings.removeCertificate".loc, isPresented: $certificateRemoveAlert.show) {
            Button(role: .destructive) {
                certificateRemoveAlert.close(result: true)
            } label: {
                Text("lc.common.ok".loc)
            }

            Button("lc.common.cancel".loc, role: .cancel) {
                certificateRemoveAlert.close(result: false)
            }
        } message: {
            Text("lc.settings.removeCertificateDesc".loc)
        }
        .alert("lc.settings.importCertFromBuiltinSideStore".loc, isPresented: $certificateImportFromBuiltInSideStoreAlert.show) {
            Button {
                certificateImportFromBuiltInSideStoreAlert.close(result: true)
            } label: {
                Text("lc.common.ok".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                certificateImportFromBuiltInSideStoreAlert.close(result: false)
            }
        } message: {
            Text("lc.settings.importCertFromBuiltinSideStoreDesc".loc)
        }
        .betterFileImporter(isPresented: $certificateImportFileAlert.show, types: [.p12], multiple: false, callback: { fileUrls in
            certificateImportFileAlert.close(result: fileUrls[0])
        }, onDismiss: {
            certificateImportFileAlert.close(result: nil)
        })
        .textFieldAlert(
            isPresented: $certificateImportPasswordAlert.show,
            title: "lc.settings.importCertificateInputPassword".loc,
            text: $certificateImportPasswordAlert.initVal,
            placeholder: "",
            action: { newText in
                certificateImportPasswordAlert.close(result: newText)
            },
            actionCancel: {_ in
                certificateImportPasswordAlert.close(result: nil)
                certificateImportPasswordAlert.show = false
            }
        )
        .onAppear() {
            if !isViewAppeared {
                guard sharedModel.selectedTab == .settings, let link = sharedModel.deepLink else { return }
                sharedModel.deepLink = nil
                handleURL(url: link)
                isViewAppeared = true
            }
        }
        .onChange(of: sharedModel.deepLink) { _, link in
            guard sharedModel.selectedTab == .settings, let link else { return }
            sharedModel.deepLink = nil
            handleURL(url: link)
        }
    }
    
    func openGitHub() {
        UIApplication.shared.open(URL(string: "https://github.com/LiveContainer/LiveContainer")!)
    }
    
    func openGitHub2() {
        UIApplication.shared.open(URL(string: "https://github.com/hugeBlack")!)
    }
    
    func openTwitter() {
        UIApplication.shared.open(URL(string: "https://twitter.com/khanhduytran0")!)
    }

    func clearNotifications() {
        let notificationCenter = UNUserNotificationCenter.current()
        notificationCenter.removeAllDeliveredNotifications()
        notificationCenter.removeAllPendingNotificationRequests()
        if #available(iOS 16.0, *) {
            notificationCenter.setBadgeCount(0)
        } else {
            UIApplication.shared.applicationIconBadgeNumber = 0
        }
    }

    func export() {
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        
        // 1. Copy embedded.mobileprovision from the main bundle to Documents
        if let embeddedURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision") {
            let destinationURL = documentsURL.appendingPathComponent("embedded.mobileprovision")
            do {
                try fileManager.copyItem(at: embeddedURL, to: destinationURL)
                print("Successfully copied embedded.mobileprovision to Documents.")
            } catch {
                print("Error copying embedded.mobileprovision: \(error)")
            }
        } else {
            print("embedded.mobileprovision not found in the main bundle.")
        }
        
        // 2. Read "certData" from UserDefaults and save to cert.p12 in Documents
        if let certData = LCUtils.certificateData() {
            let certFileURL = documentsURL.appendingPathComponent("cert.p12")
            do {
                try certData.write(to: certFileURL)
                print("Successfully wrote certData to cert.p12 in Documents.")
            } catch {
                print("Error writing certData to cert.p12: \(error)")
            }
        } else {
            print("certData not found in UserDefaults.")
        }
        
        // 3. Read "certPassword" from UserDefaults and save to pass.txt in Documents
        if let certPassword = LCSharedUtils.certificatePassword() {
            let passwordFileURL = documentsURL.appendingPathComponent("pass.txt")
            do {
                try certPassword.write(to: passwordFileURL, atomically: true, encoding: .utf8)
                print("Successfully wrote certPassword to pass.txt in Documents.")
            } catch {
                print("Error writing certPassword to pass.txt: \(error)")
            }
        } else {
            print("certPassword not found in UserDefaults.")
        }
    }
    
    func exportMainBundle() {
        let url = Bundle.main.bundleURL
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        do {
            let destinationURL = documentsURL.appendingPathComponent(url.lastPathComponent)
            try fileManager.copyItem(at: url, to: destinationURL)
            print("Successfully copied main bundle to Documents.")
        } catch {
            print("Error copying main bundle \(error)")
        }
    }
    
    func resetSymbolOffsets() {
        LCUtils.appGroupUserDefault.removeObject(forKey: "symbolOffsetCache")
    }
    
    func presentFLEXOverlay() {
        let manager = (NSClassFromString("FLEXManager") as? NSObject.Type)?.perform(NSSelectorFromString("sharedManager"))
            .takeUnretainedValue() as? NSObject
        manager?.perform(NSSelectorFromString("showExplorer"))
    }
    
    func importCertificate() async {
        guard let doImport = await certificateImportAlert.open(), doImport else {
            return
        }
        guard let certificateURL = await certificateImportFileAlert.open() else {
            return
        }
        guard let certificatePassword = await certificateImportPasswordAlert.open() else {
            return
        }
        let certificateData : Data
        do {
            certificateData = try Data(contentsOf: certificateURL)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
            return
        }
        
        guard let certTeamId = LCUtils.getCertTeamId(withKeyData: certificateData, password: certificatePassword),
              certTeamId == LCSharedUtils.teamIdentifier() else {
            errorInfo = "lc.settings.invalidCertError".loc
            errorShow = true
            return
        }

        LCUtils.appGroupUserDefault.set(certificateData, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(certificatePassword, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(NSDate.now, forKey: "LCCertificateUpdateDate")
        certificateDataFound = true

        UserDefaults.standard.set(LCSharedUtils.appGroupID(), forKey: "LCAppGroupID")
    }
    
    func importCertificateFromSideStore() async {
        if UserDefaults.sideStoreExist() {
            if let ans = await certificateImportFromBuiltInSideStoreAlert.open(), ans {
                let query: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: "signingCertificate",
                    kSecReturnData as String: true,
                    kSecMatchLimit as String: kSecMatchLimitOne,
                    kSecAttrService as String: "com.kdt.livecontainer",
                    kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
                ]
                
                var item: CFTypeRef?
                let status = SecItemCopyMatching(query as CFDictionary, &item)
                
                guard status == errSecSuccess else {
                    if status == errSecItemNotFound {
                        errorInfo = "lc.settings.importCertFromBuiltinSideStore.certNotFounndErr".loc
                        errorShow = true
                    } else {
                        errorInfo = "Keychain read error: \(status)"
                        errorShow = true
                    }
                    return
                }
                
                guard let data = item as? Data else {
                    errorInfo = "Failed to decode certificate data"
                    errorShow = true
                    return
                }
                
                let passwordQuery: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrAccount as String: "signingCertificatePassword",
                    kSecReturnData as String: true,
                    kSecMatchLimit as String: kSecMatchLimitOne,
                    kSecAttrService as String: "com.kdt.livecontainer",
                    kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
                ]
                
                var passwordItem: CFTypeRef?
                let passwordStatus = SecItemCopyMatching(passwordQuery as CFDictionary, &passwordItem)
                var password = ""
                if passwordStatus == errSecSuccess,
                   let passwordData = passwordItem as? Data,
                   let pwd = String(data: passwordData, encoding: .utf8) {
                    password = pwd
                }
                
                onSideStoreCertificateCallback(certificateData: data, password: password)
                
                return
            }
        }
        
        let storeScheme : String
        if store == .AltStore {
            storeScheme = "altstore-classic"
        } else {
            storeScheme = "sidestore"
        }
        
        guard let url = URL(string: "\(storeScheme.lowercased())://certificate?callback_template=livecontainer%3A%2F%2Fcertificate%3Fcert%3D%24%28BASE64_CERT%29%26password%3D%24%28PASSWORD%29") else {
            errorInfo = "Failed to initialize certificate import URL."
            errorShow = true
            return
        }
        await UIApplication.shared.open(url)
    }
    func onSideStoreCertificateCallback(certificateData: Data, password: String) {
        LCUtils.appGroupUserDefault.set(certificateData, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(password, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(NSDate.now, forKey: "LCCertificateUpdateDate")
        certificateDataFound = true
    }
    
    func removeCertificate() async {
        guard let doRemove = await certificateRemoveAlert.open(), doRemove else {
            return
        }

        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificateData")
        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificatePassword")
        LCUtils.appGroupUserDefault.set(nil, forKey: "LCCertificateUpdateDate")
        certificateDataFound = false

        UserDefaults.standard.set(nil, forKey: "LCAppGroupID")
    }
    
    func nukeSideStore() async {
        guard let doRemove = await certificateRemoveAlert.open(), doRemove else {
            return
        }
        do {
            let fm = FileManager.default
            let sidestoreAppGroupURL = LCPath.lcGroupDocPath.deletingLastPathComponent()
            try fm.removeItem(at: sidestoreAppGroupURL.appendingPathComponent("Database"))
            try fm.removeItem(at: sidestoreAppGroupURL.appendingPathComponent("Apps"))
        } catch {
            print("wtf \(error)")
        }
    }
    
    func exportDyld() {
        let url = URL(fileURLWithPath: "/usr/lib/dyld")
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        do {
            let destinationURL = documentsURL.appendingPathComponent(url.lastPathComponent)
            try fileManager.copyItem(at: url, to: destinationURL)
            print("Successfully copied dyld to Documents.")
        } catch {
            print("Error copying dyld \(error)")
        }
    }
    
    func handleURL(url: URL) {
        if url.host == "certificate" {
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
                let queryItems = components.queryItems?.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value } ?? [:]
                guard let encodedCert = queryItems["cert"]?.removingPercentEncoding,
                      let password = queryItems["password"],
                      let certData = Data(base64Encoded: encodedCert)
                else { return }
                
                onSideStoreCertificateCallback(certificateData: certData, password: password)
                
            }
        }
    }
}
