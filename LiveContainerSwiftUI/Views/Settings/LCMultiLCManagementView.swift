//
//  LCMultiLCManagementView.swift
//  LiveContainer
//
//  Created by s s on 2025/9/1.
//

import SwiftUI

protocol InstallAnotherLCButtonDelegate {
    func installAnotherLC(name: String) async
}

private let multiLCLaunchPriorityKey = "LCMultiLaunchPriority"

private struct LaunchPriorityLC: Identifiable, Hashable {
    let scheme: String
    let displayName: String

    var id: String { scheme }
}

private let knownLiveContainers = [
    LaunchPriorityLC(scheme: "livecontainer", displayName: "LiveContainer"),
    LaunchPriorityLC(scheme: "livecontainer2", displayName: "LiveContainer2"),
    LaunchPriorityLC(scheme: "livecontainer3", displayName: "LiveContainer3")
]

struct InstallAnotherLCButton : View {
    @State var lcName : String
    @State var detected = false
    let delegate : InstallAnotherLCButtonDelegate
    
    init(lcName: String, delegate: InstallAnotherLCButtonDelegate) {
        self._lcName = State(initialValue: lcName)
        self._detected = State(initialValue: UIApplication.shared.canOpenURL(URL(string: "\(lcName.lowercased())://")!))
        self.delegate = delegate
    }
    
    var body: some View {
        Button {
            Task { await delegate.installAnotherLC(name: lcName) }
        } label: {
            LCRow(title: lcName, systemImage: "shippingbox.fill") {
                Image(systemName: detected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(detected ? LCTheme.success : LCTheme.tertiaryLabel)
            }
        }
        .buttonStyle(.plain)
        .accessibilityValue(detected ? "lc.settings.multiLCInstall.installed".loc : "lc.settings.multiLCInstall.notInstalled".loc)
        .onForeground {
            updateInstallStatus()
        }
    }
    
    func updateInstallStatus() {
        detected = UIApplication.shared.canOpenURL(URL(string: "\(lcName.lowercased())://")!)
    }
}

struct LCMultiLCManagementView : View, InstallAnotherLCButtonDelegate {
    @AppStorage("LCMultiAllowGameCategory") var useGameCategory = false
    @AppStorage("LCMultiAllowGameMode") var allowGameMode = false
    @State var errorShow = false
    @State var errorInfo = ""
    @State var successShow = false
    @State var successInfo = ""
    
    @State private var showShareSheet = false
    @State private var shareURL : URL? = nil
    @StateObject private var installLC2Alert = AlertHelper<Int>()
    @State private var launchPriorityItems: [LaunchPriorityLC] = []

    let storeName = LCUtils.getStoreName()

    var body: some View {
        LCPage(spacing: LCTheme.s6) {
            LCSection(title: "lc.settings.multiLCInstall".loc) {
                LCRowGroup {
                    InstallAnotherLCButton(lcName: "LiveContainer2", delegate: self)
                    LCDivider()
                    InstallAnotherLCButton(lcName: "LiveContainer3", delegate: self)
                }
            }

            LCSection(title: "lc.settings.multiLCLaunchPriority".loc, footer: "lc.settings.multiLCLaunchPriorityDesc".loc) {
                LCRowGroup {
                    ForEach(Array(launchPriorityItems.enumerated()), id: \.element.id) { index, item in
                        priorityRow(item, index: index)
                        if index != launchPriorityItems.count - 1 {
                            LCDivider()
                        }
                    }
                }
            }

            LCSection(title: "lc.common.miscellaneous".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.settings.multiLCInstall.useGameCategory".loc, isOn: $useGameCategory, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LiquidSwitch("lc.settings.multiLCInstall.allowGameMode".loc, isOn: $allowGameMode, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                }
            }
        }
        .navigationTitle("lc.settings.multiLC".loc)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            reloadLaunchPriorityItems()
        }
        .alert("lc.settings.multiLCInstall".loc, isPresented: $installLC2Alert.show) {
            if(UserDefaults.sideStoreExist()) {
                Button {
                    installLC2Alert.close(result: 2)
                } label: {
                    Text("lc.settings.multiLCInstall.installWithBuiltInSideStore".loc)
                }
            }
            
            Button {
                installLC2Alert.close(result: 1)
            } label: {
                Text("lc.common.continue".loc)
            }
            
            Button("lc.common.cancel".loc, role: .cancel) {
                installLC2Alert.close(result: 0)
            }
        } message: {
            Text("lc.settings.multiLCInstallAlertDesc %@".localizeWithFormat(storeName))
        }
        .sheet(isPresented: $showShareSheet) {
            if let shareURL = shareURL {
                ActivityViewController(activityItems: [shareURL])
            }
        }
    }

    private func priorityRow(_ item: LaunchPriorityLC, index: Int) -> some View {
        HStack(spacing: LCTheme.s3) {
            LCIconTile(systemImage: "app.badge", tint: LCTheme.accent)
            Text(item.displayName)
                .font(LCFont.rowTitle)
                .foregroundStyle(LCTheme.label)
            Spacer(minLength: LCTheme.s2)
            Button {
                moveLaunchPriority(index, offset: -1)
            } label: {
                Image(systemName: "chevron.up")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(index == 0)
            .opacity(index == 0 ? 0.3 : 1)
            .accessibilityLabel("lc.common.moveUp".loc)
            Button {
                moveLaunchPriority(index, offset: 1)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.footnote.weight(.semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(index == launchPriorityItems.count - 1)
            .opacity(index == launchPriorityItems.count - 1 ? 0.3 : 1)
            .accessibilityLabel("lc.common.moveDown".loc)
        }
        .foregroundStyle(LCTheme.secondaryLabel)
        .padding(.horizontal, LCTheme.cardPadding)
        .padding(.vertical, 6)
    }

    private func moveLaunchPriority(_ index: Int, offset: Int) {
        let target = index + offset
        guard launchPriorityItems.indices.contains(index), launchPriorityItems.indices.contains(target) else { return }
        withAnimation(.spring(duration: 0.3, bounce: 0)) {
            launchPriorityItems.swapAt(index, target)
        }
        saveLaunchPriority()
    }
    
    private func isInstalled(scheme: String) -> Bool {
        if scheme == "livecontainer" {
            return true
        }
        guard let url = URL(string: "\(scheme)://") else {
            return false
        }
        return UIApplication.shared.canOpenURL(url)
    }

    private func reloadLaunchPriorityItems() {
        let installedItems = knownLiveContainers.filter { isInstalled(scheme: $0.scheme) }
        let installedByScheme = Dictionary(uniqueKeysWithValues: installedItems.map { ($0.scheme, $0) })
        let installedSchemes = Set(installedItems.map(\.scheme))
        let savedSchemes = LCUtils.appGroupUserDefault.array(forKey: multiLCLaunchPriorityKey) as? [String] ?? []
        var orderedSchemes: [String] = []

        for rawScheme in savedSchemes {
            let scheme = rawScheme.lowercased()
            guard installedSchemes.contains(scheme), !orderedSchemes.contains(scheme) else {
                continue
            }
            orderedSchemes.append(scheme)
        }

        for item in installedItems {
            if !orderedSchemes.contains(item.scheme) {
                orderedSchemes.append(item.scheme)
            }
        }

        launchPriorityItems = orderedSchemes.compactMap { installedByScheme[$0] }
        saveLaunchPriority()
    }

    private func saveLaunchPriority() {
        LCUtils.appGroupUserDefault.set(launchPriorityItems.map(\.scheme), forKey: multiLCLaunchPriorityKey)
    }

    func installAnotherLC(name: String) async {
        if !LCUtils.isAppGroupAltStoreLike() {
            errorInfo = "lc.settings.unsupportedInstallMethod".loc
            errorShow = true
            return;
        }
        
        guard let result = await installLC2Alert.open(), result != 0 else {
            return
        }
        
        do {
            var extraInfo: [String : Any] = [:]
            if useGameCategory {
                extraInfo["LSApplicationCategoryType"] = "public.app-category.games"
            }
            if allowGameMode {
                extraInfo["GCSupportsGameMode"] = true
                extraInfo["LSSupportsGameMode"] = true
            }
            let packedIpaUrl = try LCUtils.archiveIPA(withBundleName: name, includingExtraInfoDict: extraInfo)
            
            shareURL = packedIpaUrl
            
            if(result == 2) {
                let launchURLStr = packedIpaUrl.absoluteString
                let bookmark = try packedIpaUrl.bookmarkData(
                    options: URL.BookmarkCreationOptions(rawValue: 1 << 11),
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                LCUtils.appGroupUserDefault.set(bookmark, forKey: "LCLaunchExtensionFileBookmark")
                LCUtils.openSideStore(urlStr: launchURLStr)
                return
            }
            
            showShareSheet = true
            
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }
}
