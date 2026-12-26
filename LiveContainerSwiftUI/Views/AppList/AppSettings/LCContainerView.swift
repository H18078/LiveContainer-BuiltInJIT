//
//  LCContainerView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/12/6.
//

import SwiftUI

protocol LCContainerViewDelegate {
    func unbindContainer(container: LCContainer)
    func setDefaultContainer(container: LCContainer)
    func saveContainer(container: LCContainer)
    
    func getSettingsBundle() -> Bundle?
    func getContainerURL(container: LCContainer) -> URL
    func getBundleId() -> String
}

struct LCContainerView : View {
    @ObservedObject var container : LCContainer
    let delegate : LCContainerViewDelegate
    @Binding var uiDefaultDataFolder : String?
    @State var settingsBundle : Bundle? = nil
    
    @StateObject private var removeContainerAlert = YesNoHelper()
    @StateObject private var deleteDataAlert = YesNoHelper()
    @StateObject private var removeKeychainAlert = YesNoHelper()
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sharedModel : SharedModel
    @State private var typingContainerName : String = ""
    @State private var typingIDFV: String = ""
    @State private var inUse = false
    @State private var runningLC : String? = nil
    
    @State private var errorShow = false
    @State private var errorInfo = ""
    @State private var successShow = false
    @State private var successInfo = ""
    
    init(container: LCContainer, uiDefaultDataFolder : Binding<String?>, delegate: LCContainerViewDelegate) {
        self._container = ObservedObject(initialValue: container)
        self.delegate = delegate
        self._typingContainerName = State(initialValue: container.name)
        self._uiDefaultDataFolder = Binding(projectedValue: uiDefaultDataFolder)
    }
    
    var body: some View {
        LCPage(spacing: LCTheme.s6) {
            if !(container.storageBookMark != nil && container.resolvedContainerURL == nil) {
                LCSection(title: "lc.container.containerName".loc, footer: "lc.container.defaultContainerDesc".loc) {
                    LCRowGroup {
                        HStack(spacing: LCTheme.s3) {
                            Text("lc.container.containerName".loc)
                                .font(LCFont.rowTitle)
                                .foregroundStyle(LCTheme.label)
                            Spacer(minLength: LCTheme.s2)
                            TextField("lc.container.containerName".loc, text: $typingContainerName)
                                .multilineTextAlignment(.trailing)
                                .font(.subheadline)
                                .onSubmit {
                                    container.name = typingContainerName
                                    saveContainer()
                                }
                        }
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 14)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.container.containerFolderName".loc) {
                            Text(container.folderName)
                                .font(.subheadline)
                                .lineLimit(1)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.container.isolateAppGroup".loc, isOn: $container.isolateAppGroup, style: .lc)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                            .onChange(of: container.isolateAppGroup) { _, _ in
                                saveContainer()
                            }
                        if let settingsBundle {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCNavLink(title: "lc.container.preferences".loc, systemImage: "slider.horizontal.3") {
                                AppPreferenceView(bundleId: delegate.getBundleId(), settingsBundle: settingsBundle, containerURL: delegate.getContainerURL(container: container))
                            }
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        if container.folderName == uiDefaultDataFolder {
                            LCRow(title: "lc.container.alreadyDefaultContainer".loc) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(LCTheme.success)
                            }
                        } else {
                            Button {
                                setAsDefault()
                            } label: {
                                LCRow(title: "lc.container.setDefaultContainer".loc, systemImage: "star")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LCSection {
                    LCRowGroup {
                        LiquidSwitch("lc.container.spoofIdentifierForVendor".loc, isOn: $container.spoofIdentifierForVendor, style: .lc)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                            .onChange(of: container.spoofIdentifierForVendor) { _, _ in
                                saveContainer()
                            }
                        if container.spoofIdentifierForVendor {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            HStack(spacing: LCTheme.s3) {
                                Text("UUID")
                                    .font(LCFont.rowTitle)
                                    .foregroundStyle(LCTheme.label)
                                Spacer(minLength: LCTheme.s2)
                                TextField("lc.common.auto".loc, text: $typingIDFV)
                                    .multilineTextAlignment(.trailing)
                                    .font(.subheadline)
                                    .onSubmit {
                                        saveIDFV()
                                    }
                            }
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 14)
                        }
                    }
                }

                LCSection {
                    LCRowGroup {
                        if inUse {
                            LCRow(title: "lc.container.inUse".loc, systemImage: "lock.fill", iconTint: LCTheme.warning)
                        } else {
                            if !container.isShared || container.storageBookMark != nil {
                                Button {
                                    openDataFolder()
                                } label: {
                                    LCRow(title: "lc.appBanner.openDataFolder".loc, systemImage: "folder")
                                }
                                .buttonStyle(.plain)
                                LCDivider(leadingInset: LCTheme.cardPadding)
                                Button {
                                    unbindContainer()
                                } label: {
                                    LCRow(title: "lc.container.unbind".loc, systemImage: "link.badge.minus")
                                }
                                .buttonStyle(.plain)
                                LCDivider(leadingInset: LCTheme.cardPadding)
                            }
                            Button(role: .destructive) {
                                Task { await deleteData() }
                            } label: {
                                LCRow(title: "lc.container.deleteData".loc, systemImage: "trash", iconTint: LCTheme.destructive)
                            }
                            .buttonStyle(.plain)
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button(role: .destructive) {
                                Task { await cleanUpKeychain() }
                            } label: {
                                LCRow(title: "lc.settings.cleanKeychain".loc, systemImage: "key.fill", iconTint: LCTheme.destructive)
                            }
                            .buttonStyle(.plain)
                            if container.storageBookMark == nil {
                                LCDivider(leadingInset: LCTheme.cardPadding)
                                Button(role: .destructive) {
                                    Task { await removeContainer() }
                                } label: {
                                    LCRow(title: "lc.container.removeContainer".loc, systemImage: "xmark.circle", iconTint: LCTheme.destructive)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            } else {
                LCSection {
                    LCRowGroup {
                        LCRow(
                            title: container.bookmarkResolved ? "lc.container.externalStorageUnavailable".loc : "lc.container.bookmarkResolveInProgress".loc,
                            systemImage: "externaldrive.badge.questionmark",
                            iconTint: LCTheme.warning
                        )
                    }
                }
                LCSection {
                    LCRowGroup {
                        Button(role: .destructive) {
                            Task { await removeContainer() }
                        } label: {
                            LCRow(title: "lc.container.removeContainer".loc, systemImage: "xmark.circle", iconTint: LCTheme.destructive)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle(container.name)
        .navigationBarTitleDisplayMode(.inline)
        .alert("lc.common.error".loc, isPresented: $errorShow){
        } message: {
            Text(errorInfo)
        }
        .alert("lc.common.success".loc, isPresented: $successShow){
        } message: {
            Text(successInfo)
        }
        .alert("lc.container.removeContainer".loc, isPresented: $removeContainerAlert.show) {
            Button(role: .destructive) {
                removeContainerAlert.close(result: true)
            } label: {
                Text("lc.common.delete".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                removeContainerAlert.close(result: false)
            }
        } message: {
            Text("lc.container.removeContainerDesc".loc)
        }
        .alert("lc.container.deleteData".loc, isPresented: $deleteDataAlert.show) {
            Button(role: .destructive) {
                deleteDataAlert.close(result: true)
            } label: {
                Text("lc.common.delete".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                deleteDataAlert.close(result: false)
            }
        } message: {
            Text("lc.container.deleteDataDesc".loc)
        }
        .alert("lc.settings.cleanKeychain".loc, isPresented: $removeKeychainAlert.show) {
            Button(role: .destructive) {
                removeKeychainAlert.close(result: true)
            } label: {
                Text("lc.common.delete".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                removeKeychainAlert.close(result: false)
            }
        } message: {
            Text("lc.container.removeKeychainDesc".loc)
        }
        .onAppear() {
            container.reloadInfoPlist()
            if let spoofedIDFV = container.spoofedIdentifier {
                typingIDFV = spoofedIDFV
            }
            settingsBundle = delegate.getSettingsBundle()
            runningLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName)
            inUse = runningLC != nil
        }
    }
    
    func saveIDFV() {
        guard let newIDFV = UUID(uuidString: typingIDFV) else {
            errorInfo = "lc.container.invalidIDFV".loc
            errorShow = true
            return
        }
        container.spoofedIdentifier = newIDFV.uuidString
        delegate.saveContainer(container: container)
    }

    func saveContainer() {
        if let usingLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
            errorInfo = "lc.container.inUseBy %@".localizeWithFormat(usingLC)
            errorShow = true
            return
        }
        
        delegate.saveContainer(container: container)
    }
    
    func openDataFolder() {
        let url = URL(string:"shareddocuments://\(LCPath.dataPath.path)/\(container.folderName)")
        UIApplication.shared.open(url!)
    }
    
    func setAsDefault() {
        delegate.setDefaultContainer(container: container)
    }
    
    func removeContainer() async {
        if let usingLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
            errorInfo = "lc.container.inUseBy %@".localizeWithFormat(usingLC)
            errorShow = true
            return
        }
        guard let ans = await removeContainerAlert.open(), ans else {
            return
        }
        do {
            let fm = FileManager.default
            try fm.removeItem(at: container.containerURL)
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
            return
        }
        
        dismiss()
        delegate.unbindContainer(container: container)
    }
    
    func unbindContainer() {
        if let usingLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
            errorInfo = "lc.container.inUseBy %@".localizeWithFormat(usingLC)
            errorShow = true
            return
        }
        
        dismiss()
        delegate.unbindContainer(container: container)
    }
    
    func cleanUpKeychain() async {
        if let usingLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
            errorInfo = "lc.container.inUseBy %@".localizeWithFormat(usingLC)
            errorShow = true
            return
        }
        guard let ans = await removeKeychainAlert.open(), ans else {
            return
        }
        
        LCUtils.removeAppKeychain(dataUUID: container.folderName)
    }
    
    func deleteData() async {
        if let usingLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
            errorInfo = "lc.container.inUseBy %@".localizeWithFormat(usingLC)
            errorShow = true
            return
        }
        guard let ans = await deleteDataAlert.open(), ans else {
            return
        }
        do {
            let fm = FileManager.default
            for file in try fm.contentsOfDirectory(at: container.containerURL, includingPropertiesForKeys: nil) {
                if file.lastPathComponent == "LCContainerInfo.plist" {
                    continue
                }
                try fm.removeItem(at: file)
            }
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }
}
