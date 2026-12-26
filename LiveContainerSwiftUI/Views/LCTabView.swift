//
//  TabView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/8/21.
//

import Foundation
import SwiftUI

struct LCTabView: View {
    @State var errorShow = false
    @State var crashReportShow = false
    @State var errorInfo = ""
    
    @EnvironmentObject var sharedModel : SharedModel
    @EnvironmentObject var sceneDelegate: SceneDelegate
    @State var shouldToggleMainWindowOpen = false
    @Environment(\.scenePhase) var scenePhase
    @StateObject var downloadHelper = DownloadHelper()
    /// True while guest apps run in the multitask layer (their windows live in
    /// this window, so the dock hides).
    @State private var multitaskActive = false

    let pub = NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)
    
    /// The dock in LiveContainer's colours: the selected bubble floods with the
    /// accent and its symbol turns white, the others stay a clear dark grey.
    private static let dockStyle = FloatingDock.Style(
        surface: LCTheme.surface,
        indicator: LCTheme.accent,
        selectedInk: LCTheme.onAccent,
        inactive: Color(light: 0x4A4A4A, dark: 0xC8C8C8),
        badge: LCTheme.accent
    )

    /// The tabs the dock shows, in order: the sources and tweaks tabs need the
    /// primary LiveContainer (multiLCStatus 2 hides them).
    private var tabOrder: [LCTabIdentifier] {
        if sharedModel.multiLCStatus == 2 { return [.apps, .settings] }
        return [.sources, .apps, .tweaks, .settings]
    }

    /// One tab's page: visible, hittable and readable by VoiceOver only while
    /// it is the selected tab.
    @ViewBuilder
    private func tabPage<Content: View>(_ content: Content, tab: LCTabIdentifier) -> some View {
        let active = sharedModel.selectedTab == tab
        content
            .opacity(active ? 1 : 0)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
            .zIndex(active ? 1 : 0)
    }

    private func dockItem(_ tab: LCTabIdentifier) -> FloatingDock.Item {
        switch tab {
        case .sources: return .init("lc.tabView.sources".loc, systemImage: "books.vertical.fill")
        case .apps: return .init("lc.tabView.apps".loc, systemImage: "square.stack.3d.up.fill")
        case .tweaks: return .init("lc.tabView.tweaks".loc, systemImage: "wrench.and.screwdriver.fill")
        case .settings: return .init("lc.tabView.settings".loc, systemImage: "gearshape.fill")
        }
    }

    /// The dock's selection, mapped onto the shared tab state (the dock
    /// indexes the tabs it shows, not every case of the enum).
    private var dockSelection: Binding<Int> {
        Binding(
            get: { tabOrder.firstIndex(of: sharedModel.selectedTab) ?? (tabOrder.count > 1 ? 1 : 0) },
            set: { index in
                guard tabOrder.indices.contains(index) else { return }
                sharedModel.selectedTab = tabOrder[index]
            }
        )
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            // Every tab stays mounted (its navigation stack, scroll position and
            // state survive switches); only the selected one is visible. No
            // TabView: its hidden bar fought the floating dock and lost the tab
            // content after a scene change.
            ZStack {
                if sharedModel.multiLCStatus != 2 {
                    tabPage(LCSourcesView(), tab: .sources)
                    tabPage(LCTweaksView(), tab: .tweaks)
                }
                tabPage(LCAppListView(), tab: .apps)
                tabPage(LCSettingsView(), tab: .settings)
            }
            .downloadAlert(helper: downloadHelper)
            .environmentObject(downloadHelper)

            // While guest apps run in the multitask layer, their windows sit in
            // the same window as this UI; the dock steps aside so it never
            // floats over a guest app.
            if !multitaskActive {
                FloatingDock(items: tabOrder.map(dockItem), selection: dockSelection, style: Self.dockStyle)
                    .padding(.bottom, LCTheme.s1)
                    .accessibilitySortPriority(1)
                    .transition(.opacity)
            }
        }
        .lcPageBackground()
        .alert("lc.common.error".loc, isPresented: $errorShow){
            Button("lc.common.ok".loc, action: {
            })
            Button("lc.common.copy".loc, action: {
                copyError()
            })
        } message: {
            Text(errorInfo)
        }
        .sheet(isPresented: $crashReportShow) {
            NavigationStack {
                ScrollView {
                    Text(errorInfo)
                        .font(.footnote.monospaced())
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(LCTheme.pagePadding)
                }
                .lcPageBackground()
                .navigationTitle("lc.common.error".loc)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        if let log = UserDefaults.lcShared().url(forKey: "LC32BitTranslationLayerLogFile") {
                            ShareLink(item: log)
                        } else {
                            ShareLink(item: errorInfo)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("lc.common.ok".loc, action: {
                            crashReportShow = false
                        })
                    }
                }
            }
        }
        .task {
            closeDuplicatedWindow()
            checkLastLaunchError()
            checkTeamId()
            checkAndSaveBundleId()
            checkGetTaskAllow()
            checkPrivateContainerBookmark()
        }
        .task {
            // The multitask layer has no SwiftUI state to observe; a light poll
            // keeps the dock out of its way while guest apps are up.
            while !Task.isCancelled {
                let active = MultitaskManager.isMultitasking()
                if active != multitaskActive {
                    withAnimation(.easeInOut(duration: 0.2)) { multitaskActive = active }
                }
                try? await Task.sleep(for: .milliseconds(400))
            }
        }
        .onReceive(pub) { out in
            if let scene1 = sceneDelegate.window?.windowScene, let scene2 = out.object as? UIWindowScene, scene1 == scene2 {
                if shouldToggleMainWindowOpen {
                    DataManager.shared.model.mainWindowOpened = false
                }
            }
        }
        .onOpenURL { url in
            dispatchURL(url: url)
        }
    }
    
    func dispatchURL(url: URL) {
        repeat {
            if url.isFileURL {
                sharedModel.selectedTab = .apps
                break
            }
            if url.scheme?.lowercased() == "sidestore" {
                sharedModel.selectedTab = .apps
                break
            }
            
            guard let host = url.host?.lowercased() else {
                return
            }
            
            switch host {
            case "livecontainer-launch", "install", "open-web-page", "open-url":
                sharedModel.selectedTab = .apps
            case "certificate":
                sharedModel.selectedTab = .settings
            case "source":
                sharedModel.selectedTab = .sources
            default:
                return
            }
            
        } while(false)

        sharedModel.deepLink = url
    }
    
    func closeDuplicatedWindow() {
        if let session = sceneDelegate.window?.windowScene?.session, DataManager.shared.model.mainWindowOpened {
            UIApplication.shared.requestSceneSessionDestruction(session, options: nil) { e in
                print(e)
            }
        } else {
            shouldToggleMainWindowOpen = true
        }
        DataManager.shared.model.mainWindowOpened = true
    }
    
    func checkLastLaunchError() {
        var errorStr = UserDefaults.standard.string(forKey: "error")
        
        if errorStr == nil && UserDefaults.standard.bool(forKey: "SigningInProgress") {
            errorStr = "lc.signer.crashDuringSignErr".loc
            UserDefaults.standard.removeObject(forKey: "SigningInProgress")
        }
        
        guard let errorStr else {
            return
        }
        UserDefaults.standard.removeObject(forKey: "error")
        errorInfo = errorStr
        crashReportShow = true
    }
    
    func copyError() {
        UIPasteboard.general.string = errorInfo
    }
    
    func checkTeamId() {
        if let certificateTeamId = UserDefaults.standard.string(forKey: "LCCertificateTeamId") {
            if DataManager.shared.model.multiLCStatus != 2 {
                return
            }
            
            guard let primaryLCTeamId = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if certificateTeamId != primaryLCTeamId {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
                return
            }
            return
        }
        
        guard let currentTeamId = LCSharedUtils.teamIdentifier() else {
            print("Failed to determine team id.")
            return
        }
        
        if DataManager.shared.model.multiLCStatus == 2 {
            guard let primaryLCTeamId = Bundle.main.infoDictionary?["PrimaryLiveContainerTeamId"] as? String else {
                print("Unable to find PrimaryLiveContainerTeamId")
                return
            }
            if currentTeamId != primaryLCTeamId {
                errorInfo = "lc.settings.multiLC.teamIdMismatch".loc
                errorShow = true
                return
            }
        }
        UserDefaults.standard.set(currentTeamId, forKey: "LCCertificateTeamId")
    }
    
    func checkAndSaveBundleId() {
        if DataManager.shared.model.multiLCStatus == 2 {
            let scheme = UserDefaults.lcAppUrlScheme() ?? ""
            LCUtils.appGroupUserDefault.set(Bundle.main.bundleIdentifier, forKey: "LCBundleID.\(scheme)")
        }
        
        if UserDefaults.standard.bool(forKey: "LCBundleIdChecked") {
            return
        }
        
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "application-identifier" as CFString, nil), let appIdentifier = value.takeRetainedValue() as? String else {
            errorInfo = "Unable to determine application-identifier"
            errorShow = true
            return
        }
        
        guard let bundleId = Bundle.main.bundleIdentifier else {
            return
        }
        
        var correctBundleId = ""
        if appIdentifier.count > 11 {
            let startIndex = appIdentifier.index(appIdentifier.startIndex, offsetBy: 11)
            correctBundleId = String(appIdentifier[startIndex...])
        }
        
        if(bundleId != correctBundleId) {
            errorInfo = "lc.settings.bundleIdMismatch %@ %@".localizeWithFormat(bundleId, correctBundleId)
            errorShow = true
        }
        UserDefaults.standard.set(true, forKey: "LCBundleIdChecked")
    }
    
    func checkGetTaskAllow() {
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "get-task-allow" as CFString, nil), (value.takeRetainedValue() as? NSNumber)?.boolValue ?? false else {
            errorInfo = "lc.settings.notDevCert".loc
            errorShow = true
            return
        }
    }
    
    func checkPrivateContainerBookmark() {
        if sharedModel.multiLCStatus == 2 {
            return
        }
        if LCUtils.appGroupUserDefault.object(forKey: "LCLaunchExtensionPrivateDocBookmark") != nil {
            return
        }
        
        guard let bookmark = LCUtils.bookmark(for: LCPath.docPath) else {
            errorInfo = "Failed to create bookmark for Documents folder?"
            errorShow = true
            return
        }
        LCUtils.appGroupUserDefault.set(bookmark, forKey: "LCLaunchExtensionPrivateDocBookmark")
    }
}
