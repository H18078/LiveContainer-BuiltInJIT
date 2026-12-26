//
//  LCAppSettingsView.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/9/16.
//

import Foundation
import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct LCAppSettingsView: View {
    @State private var documentPickerCoordinator = DocumentPickerCoordinator()

    private class DocumentPickerCoordinator: NSObject, UIDocumentPickerDelegate {
        var onDocumentPicked: ((URL) -> Void)?

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onDocumentPicked?(url)
        }
    }
    
    private var appInfo : LCAppInfo
    
    @ObservedObject private var model : LCAppModel
    

    @StateObject private var renameFolderInput = InputHelper()
    @StateObject private var moveToAppGroupAlert = YesNoHelper()
    @StateObject private var moveToPrivateDocAlert = YesNoHelper()
    @StateObject private var signUnsignedAlert = YesNoHelper()
    @StateObject private var addExternalNonLocalContainerWarningAlert = YesNoHelper()
    @State var choosingStorage = false
    
    @State private var errorShow = false
    @State private var errorInfo = ""
    @State private var selectUnusedContainerSheetShow = false
    
    @EnvironmentObject private var sharedModel : SharedModel
    
    init(model: LCAppModel) {
        self.appInfo = model.appInfo
        self._model = ObservedObject(wrappedValue: model)
    }
    
    var body: some View {
        LCPage(spacing: LCTheme.s6) {
            // MARK: Data
            LCSection(title: "lc.common.data".loc) {
                LCRowGroup {
                    LCRow(title: "lc.appSettings.bundleId".loc) {
                        Text(appInfo.relativeBundlePath)
                            .font(.subheadline)
                            .multilineTextAlignment(.trailing)
                            .textSelection(.enabled)
                    }
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    HStack(spacing: LCTheme.s3) {
                        Text("lc.appSettings.remark".loc)
                            .font(LCFont.rowTitle)
                            .foregroundStyle(LCTheme.label)
                        Spacer(minLength: LCTheme.s2)
                        TextField("lc.appSettings.remarkPlaceholder".loc, text: $model.uiRemark)
                            .multilineTextAlignment(.trailing)
                            .font(.subheadline)
                    }
                    .padding(.horizontal, LCTheme.cardPadding)
                    .padding(.vertical, 14)
                    LCDivider(leadingInset: LCTheme.cardPadding)

                    if !model.uiIsShared {
                        HStack(spacing: LCTheme.s3) {
                            Text("lc.appSettings.tweakFolder".loc)
                                .font(LCFont.rowTitle)
                                .foregroundStyle(LCTheme.label)
                            Spacer(minLength: LCTheme.s2)
                            Menu {
                                Picker(selection: $model.uiTweakFolder, label: Text("")) {
                                    Label("lc.common.none".loc, systemImage: "nosign").tag(Optional<String>(nil))
                                    ForEach(sharedModel.tweakFolderNames, id: \.self) { folderName in
                                        Text(folderName).tag(Optional(folderName))
                                    }
                                }
                            } label: {
                                HStack(spacing: LCTheme.s1) {
                                    Text(model.uiTweakFolder ?? "lc.common.none".loc)
                                        .font(.subheadline)
                                        .lineLimit(1)
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.caption.weight(.semibold))
                                }
                                .foregroundStyle(LCTheme.accent)
                            }
                        }
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 14)
                    } else {
                        LCRow(title: "lc.appSettings.tweakFolder".loc) {
                            Text(model.uiTweakFolder ?? "lc.common.none".loc)
                                .font(.subheadline)
                                .multilineTextAlignment(.trailing)
                        }
                    }

                    if !model.uiIsShared {
                        if LCUtils.isAppGroupAltStoreLike() || LCUtils.store() == .ADP {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                Task { await moveToAppGroup() }
                            } label: {
                                LCRow(title: "lc.appSettings.toSharedApp".loc, systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.plain)
                        }
                    } else if sharedModel.multiLCStatus != 2 {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            Task { await movePrivateDoc() }
                        } label: {
                            LCRow(title: "lc.appSettings.toPrivateApp".loc, systemImage: "arrow.down.left.square")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // MARK: Containers
            LCSection(title: "lc.common.container".loc) {
                LCRowGroup {
                    ForEach(Array(model.uiContainers.enumerated()), id: \.element) { _, container in
                        LCNavLink(title: container.name, systemImage: "internaldrive") {
                            LCContainerView(container: container, uiDefaultDataFolder: $model.uiDefaultDataFolder, delegate: self)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                    }
                    if model.uiContainers.count < SharedModel.keychainAccessGroupCount {
                        Button {
                            Task { await createFolder() }
                        } label: {
                            LCRow(title: "lc.appSettings.newDataFolder".loc, systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.plain)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            choosingStorage = true
                        } label: {
                            LCRow(title: "lc.appSettings.selectExternalStorage".loc, systemImage: "externaldrive")
                        }
                        .buttonStyle(.plain)
                        if !model.uiIsShared {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            Button {
                                selectUnusedContainerSheetShow = true
                            } label: {
                                LCRow(title: "lc.container.selectUnused".loc, systemImage: "checklist")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // MARK: JIT
            LCSection(footer: jitFooterText) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.helperProcessesSupport".loc, isOn: $model.uiHelperProcessesSupport, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                        .disabled(model.uiIs32bit)
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LiquidSwitch("lc.appSettings.launchWithJit".loc, isOn: $model.uiIsJITNeeded, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                        .disabled(model.uiIs32bit)
                    if #available(iOS 17.4, *), model.uiIsJITNeeded, !model.uiIs32bit {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.appSettings.jit26.script".loc, systemImage: "curlybraces") {
                            HStack(spacing: LCTheme.s2) {
                                if let base64String = model.jitLaunchScriptJs, !base64String.isEmpty {
                                    Text("lc.appSettings.jit26.scriptLoaded".loc)
                                        .font(.footnote)
                                        .foregroundStyle(LCTheme.secondaryLabel)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Button {
                                        model.jitLaunchScriptJs = nil
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(LCTheme.tertiaryLabel)
                                            .frame(width: 44, height: 44)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("lc.common.remove".loc)
                                } else {
                                    Text("lc.common.noFileSelected".loc)
                                        .font(.footnote)
                                        .foregroundStyle(LCTheme.secondaryLabel)
                                }
                                Button {
                                    presentScriptPicker()
                                } label: {
                                    Text("lc.common.select".loc)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(LCTheme.accent)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if model.uiIs32bit {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        HStack(spacing: LCTheme.s3) {
                            Text("lc.appSettings.selected32BitEmulator".loc)
                                .font(LCFont.rowTitle)
                                .foregroundStyle(LCTheme.label)
                            Spacer(minLength: LCTheme.s2)
                            Picker("", selection: $model.uiSelected32BitEmulator) {
                                Text("lc.common.default".loc).tag("")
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

            // MARK: Lock & hide
            LCSection(footer: model.uiIsLocked ? "lc.appSettings.hideAppDesc".loc : nil) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.lockApp".loc, isOn: $model.uiIsLocked, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                        .onChange(of: model.uiIsLocked) { _, newValue in
                            Task { await model.setLocked(newLockState: newValue) }
                        }
                    if model.uiIsLocked {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.appSettings.hideApp".loc, isOn: $model.uiIsHidden, style: .lc)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                            .onChange(of: model.uiIsHidden) { _, _ in
                                Task { await toggleHidden() }
                            }
                    }
                }
            }

            // MARK: Multitask
            LCSection {
                LCRowGroup {
                    HStack(spacing: LCTheme.s3) {
                        Text("lc.appBanner.multitask".loc)
                            .font(LCFont.rowTitle)
                            .foregroundStyle(LCTheme.label)
                        Spacer(minLength: LCTheme.s2)
                        Picker("", selection: $model.uiIsMultitaskModeSpecificed) {
                            Text("lc.common.default".loc).tag(MultitaskSpecified.default)
                            Text("lc.common.no".loc).tag(MultitaskSpecified.no)
                            Text("lc.common.yes".loc).tag(MultitaskSpecified.yes)
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .tint(LCTheme.accent)
                    }
                    .padding(.horizontal, LCTheme.cardPadding)
                    .padding(.vertical, 8)
                }
            }

            // MARK: Language
            LCSection {
                LCRowGroup {
                    LCNavLink(title: "lc.common.language".loc, systemImage: "globe", value: languageDisplayValue) {
                        LCAppLanguagePickerView(model: model, reload: { loadSupportedLanguages() })
                    }
                }
            }

            // MARK: Fixes
            LCSection(title: "lc.appSettings.fixes".loc, footer: "lc.appSettings.useLCBundleIdDesc".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.fixFilePickerNew".loc, isOn: $model.uiFixFilePickerNew, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LiquidSwitch("lc.appSettings.fixLocalNotification".loc, isOn: $model.uiFixLocalNotification, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                    if #available(iOS 26.0, *) {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.appSettings.fixBackgroundTaskIdentifiers".loc, isOn: $model.uiFixBackgroundTaskIdentifiers, style: .lc)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LiquidSwitch("lc.appSettings.useLCBundleId".loc, isOn: $model.uiUseLCBundleId, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                }
            }

            // MARK: Orientation
            if SharedModel.isPhone {
                LCSection {
                    LCRowGroup {
                        HStack(spacing: LCTheme.s3) {
                            Text("lc.apppSettings.orientationLock".loc)
                                .font(LCFont.rowTitle)
                                .foregroundStyle(LCTheme.label)
                            Spacer(minLength: LCTheme.s2)
                            Picker("", selection: $model.uiOrientationLock) {
                                Text("lc.common.disabled".loc).tag(LCOrientationLock.Disabled)
                                Text("lc.apppSettings.orientationLock.landscape".loc).tag(LCOrientationLock.Landscape)
                                Text("lc.apppSettings.orientationLock.portrait".loc).tag(LCOrientationLock.Portrait)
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

            // MARK: Hiding from the guest
            LCSection(footer: "lc.appSettings.hideLiveContainerDesc".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.hideLiveContainer".loc, isOn: $model.uiHideLiveContainer, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LiquidSwitch("lc.appSettings.dontInjectTweakLoader".loc, isOn: $model.uiDontInjectTweakLoader, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                        .disabled(model.uiTweakLoaderInjectFailed)
                    if model.uiDontInjectTweakLoader {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.appSettings.dontLoadTweakLoader".loc, isOn: $model.uiDontLoadTweakLoader, style: .lc)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }
            }

            // MARK: Classic mode
            LCSection(footer: "lc.appSettings.classicModeDesc".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.classicMode".loc, isOn: $model.uiClassicMode, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                }
            }

            // MARK: SDK version
            LCSection(footer: "lc.appSettings.fspoofSDKVersionDesc".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.spoofSDKVersion".loc, isOn: $model.uiSpoofSDKVersion, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                }
            }

            // MARK: Symlinked inbox
            LCSection(footer: "lc.appSettings.fixFilePickerDesc".loc) {
                LCRowGroup {
                    LiquidSwitch("lc.appSettings.fixFilePicker".loc, isOn: $model.uiDoSymlinkInbox, style: .lc)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                }
            }

            // MARK: Force sign
            LCSection(footer: "lc.appSettings.forceSignDesc".loc) {
                LCRowGroup {
                    Button {
                        Task { await forceResign() }
                    } label: {
                        LCRow(title: "lc.appSettings.forceSign".loc, systemImage: "signature")
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isAppRunning)
                }
            }

            // MARK: Statistics
            LCSection(title: "lc.common.statistics".loc) {
                LCRowGroup {
                    LCRow(title: "lc.appList.sort.lastLaunched".loc) {
                        Text(formatDate(date: appInfo.lastLaunched))
                            .font(.subheadline)
                    }
                    LCDivider(leadingInset: LCTheme.cardPadding)
                    LCRow(title: "lc.appList.sort.installationDate".loc) {
                        Text(formatDate(date: appInfo.installationDate))
                            .font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle(appInfo.displayName())
        .navigationBarTitleDisplayMode(.inline)
        .alert("lc.common.error".loc, isPresented: $errorShow) {
            Button("lc.common.ok".loc, action: {
            })
        } message: {
            Text(errorInfo)
        }
        .textFieldAlert(
            isPresented: $renameFolderInput.show,
            title: "lc.common.enterNewFolderName".loc,
            text: $renameFolderInput.initVal,
            placeholder: "",
            action: { newText in
                renameFolderInput.close(result: newText!)
            },
            actionCancel: {_ in
                renameFolderInput.close(result: "")
            }
        )
        .alert("lc.appSettings.toSharedApp".loc, isPresented: $moveToAppGroupAlert.show) {
            Button {
                self.moveToAppGroupAlert.close(result: true)
            } label: {
                Text("lc.common.move".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                self.moveToAppGroupAlert.close(result: false)
            }
        } message: {
            Text("lc.appSettings.toSharedAppDesc".loc)
        }
        .alert("lc.appSettings.toPrivateApp".loc, isPresented: $moveToPrivateDocAlert.show) {
            Button {
                self.moveToPrivateDocAlert.close(result: true)
            } label: {
                Text("lc.common.move".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                self.moveToPrivateDocAlert.close(result: false)
            }
        } message: {
            Text("lc.appSettings.toPrivateAppDesc".loc)
        }
        .alert("lc.appSettings.forceSign".loc, isPresented: $signUnsignedAlert.show) {
            Button {
                self.signUnsignedAlert.close(result: true)
            } label: {
                Text("lc.common.ok".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                self.signUnsignedAlert.close(result: false)
            }
        } message: {
            Text("lc.appSettings.signUnsignedDesc".loc)
        }
        .alert("lc.appSettings.addExternalNonLocalContainer".loc, isPresented: $addExternalNonLocalContainerWarningAlert.show) {
            Button {
                self.addExternalNonLocalContainerWarningAlert.close(result: true)
            } label: {
                Text("lc.common.continue".loc)
            }
            Button("lc.common.cancel".loc, role: .cancel) {
                self.addExternalNonLocalContainerWarningAlert.close(result: false)
            }
        } message: {
            Text("lc.appSettings.addExternalNonLocalContainerWarningAlert".loc)
        }
        .sheet(isPresented: $selectUnusedContainerSheetShow) {
            LCSelectContainerView(isPresent: $selectUnusedContainerSheetShow, delegate: self)
        }
        .fileImporter(isPresented: $choosingStorage, allowedContentTypes: [.folder]) { result in
            Task { await importDataStorage(result: result) }
        }
    }

    private var jitFooterText: String {
        if #available(iOS 17.4, *), model.uiIsJITNeeded {
            return "lc.appSettings.launchWithJitDesc".loc + "\n" + "lc.appSettings.jit26.scriptDesc".loc
        }
        return "lc.appSettings.launchWithJitDesc".loc
    }

    private var languageDisplayValue: String {
        if model.uiSelectedLanguage == "" {
            return "lc.common.auto".loc
        }
        return Locale.current.localizedString(forIdentifier: model.uiSelectedLanguage) ?? model.uiSelectedLanguage
    }

    private func presentScriptPicker() {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.javaScript], asCopy: true)
        picker.allowsMultipleSelection = false
        documentPickerCoordinator.onDocumentPicked = { url in
            do {
                let data = try Data(contentsOf: url)
                // Store the Base64-encoded string of the file content
                model.jitLaunchScriptJs = data.base64EncodedString()
            } catch {
                errorInfo = "Failed to read file: \(error.localizedDescription)"
                errorShow = true
            }
        }
        picker.delegate = documentPickerCoordinator

        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let rootViewController = windowScene.windows.first?.rootViewController {
            rootViewController.present(picker, animated: true)
        }
    }
    
    func createFolder() async {
        let newName = NSUUID().uuidString
        guard let displayName = await renameFolderInput.open(initVal: newName), displayName != "" else {
            return
        }
        let fm = FileManager()
        let dest : URL
        if model.uiIsShared {
            dest = LCPath.lcGroupDataPath.appendingPathComponent(newName)
        } else {
            dest = LCPath.dataPath.appendingPathComponent(newName)
        }
        
        do {
            try fm.createDirectory(at: dest, withIntermediateDirectories: false)
        } catch {
            errorShow = true
            errorInfo = error.localizedDescription
            return
        }
        
        sharedModel.appDataFolderNames.append(newName)
        let newContainer = LCContainer(folderName: newName, name: displayName, isShared: model.uiIsShared)
        // assign keychain group
        var keychainGroupSet : Set<Int> = Set(minimumCapacity: 3)
        for i in 0..<SharedModel.keychainAccessGroupCount {
            keychainGroupSet.insert(i)
        }
        for container in model.uiContainers {
            keychainGroupSet.remove(container.keychainGroupId)
        }
        guard let freeKeyChainGroup = keychainGroupSet.randomElement() else {
            errorInfo = "lc.container.notEnoughKeychainGroup".loc
            errorShow = true
            return
        }
        
        model.uiContainers.append(newContainer)
        if model.uiSelectedContainer == nil {
            model.uiSelectedContainer = newContainer;
        }
        if model.uiDefaultDataFolder == nil {
            model.uiDefaultDataFolder = newName
            appInfo.dataUUID = newName
        }
        appInfo.containers = model.uiContainers;
        newContainer.makeLCContainerInfoPlist(appIdentifier: appInfo.bundleIdentifier()!, keychainGroupId: freeKeyChainGroup)
    }
    
    func importDataStorage(result: Result<URL, any Error>) async {
        do {
            let url = try result.get()
            guard url.startAccessingSecurityScopedResource() else {
                errorInfo = "unable to access directory, startAccessingSecurityScopedResource returns false"
                errorShow = true
                return
            }
            let path = url.path
            let fm = FileManager.default
            let _ = try fm.contentsOfDirectory(atPath: path)

            let v = try url.resourceValues(forKeys: [
                .volumeIsLocalKey,
                .volumeIsInternalKey,
            ])
            if !(v.volumeIsLocal == true && v.volumeIsInternal == true) {
                guard let doAdd = await addExternalNonLocalContainerWarningAlert.open(), doAdd else {
                    return
                }
            }
            
            guard let bookmark = LCUtils.bookmark(for: url) else {
                errorInfo = "Unable to generate a bookmark for the selected URL!"
                errorShow = true
                return
            }
            
            var container: LCContainer? = nil
            if fm.fileExists(atPath: url.appendingPathComponent("LCContainerInfo.plist").path) {
                let plistInfo = try PropertyListSerialization.propertyList(from: Data(contentsOf: url.appendingPathComponent("LCContainerInfo.plist")), format: nil)
                if let plistInfo = plistInfo as? [String : Any] {
                    let name = plistInfo["folderName"] as? String ?? url.lastPathComponent
                    container = LCContainer(infoDict: ["folderName": url.lastPathComponent, "name": name, "bookmarkData":bookmark], isShared: false)
                }
            }
            if container == nil {
                // it's an empty folder, we assign a new keychain group to it.
                container = LCContainer(infoDict: ["folderName": url.lastPathComponent, "name": url.lastPathComponent, "bookmarkData": bookmark], isShared: false)
                // assign keychain group
                var keychainGroupSet : Set<Int> = Set(minimumCapacity: 3)
                for i in 0..<SharedModel.keychainAccessGroupCount {
                    keychainGroupSet.insert(i)
                }
                for container in model.uiContainers {
                    keychainGroupSet.remove(container.keychainGroupId)
                }
                guard let freeKeyChainGroup = keychainGroupSet.randomElement() else {
                    errorInfo = "lc.container.notEnoughKeychainGroup".loc
                    errorShow = true
                    return
                }
                
//                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if container!.bookmarkResolved {
                        container!.makeLCContainerInfoPlist(appIdentifier: appInfo.bundleIdentifier()!, keychainGroupId: freeKeyChainGroup)
                    }
//                }
            }
            model.uiContainers.append(container!)
            appInfo.containers = model.uiContainers;
            if model.uiSelectedContainer == nil {
                model.uiSelectedContainer = container;
            }
            if model.uiDefaultDataFolder == nil {
                model.uiDefaultDataFolder = url.lastPathComponent
                appInfo.dataUUID = url.lastPathComponent
            }

        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }

    func moveToAppGroup() async {
        for container in appInfo.containers {
            if let runningLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {
                errorInfo = "lc.appSettings.appOpenInOtherLc %@ %@".localizeWithFormat(runningLC, runningLC)
                errorShow = true
                return
            }
        }
        
        guard let result = await moveToAppGroupAlert.open(), result else {
            return
        }
        
        do {
            try LCPath.ensureAppGroupPaths()

            var moves: [(URL, URL)] = [];
            moves.append((
                URL(fileURLWithPath: appInfo.bundlePath()),
                LCPath.lcGroupBundlePath.appendingPathComponent(appInfo.relativeBundlePath)
            ))
            for container in model.uiContainers {
                if container.storageBookMark != nil {
                    continue
                }
                
                moves.append((
                    LCPath.dataPath.appendingPathComponent(container.folderName),
                    LCPath.lcGroupDataPath.appendingPathComponent(container.folderName)
                ))
            }
            if let tweakFolder = appInfo.tweakFolder, tweakFolder.count > 0 {
                moves.append((
                    LCPath.tweakPath.appendingPathComponent(tweakFolder),
                    LCPath.lcGroupTweakPath.appendingPathComponent(tweakFolder)
                ))
            }
            
            try LCUtils.moveFilesAtomicallyAfterPreflight(moves)
            
            for container in model.uiContainers {
                if container.storageBookMark != nil {
                    continue
                }
                sharedModel.appDataFolderNames.removeAll(where: { s in
                    return s == container.folderName
                })
                container.isShared = true
            }
            
            if let tweakFolder = appInfo.tweakFolder, tweakFolder.count > 0 {
                sharedModel.tweakFolderNames.removeAll(where: { s in
                    return s == tweakFolder
                })
            }
            
            appInfo.setBundlePath(LCPath.lcGroupBundlePath.appendingPathComponent(appInfo.relativeBundlePath).path)
            appInfo.isShared = true
            model.uiIsShared = true
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
        
    }
    
    func movePrivateDoc() async {
        for container in appInfo.containers {
            if let runningLC = LCSharedUtils.getContainerUsingLCScheme(withFolderName: container.folderName) {                
                errorInfo = "lc.appSettings.appOpenInOtherLc %@ %@".localizeWithFormat(runningLC, runningLC)
                errorShow = true
                return
            }
        }

        guard let result = await moveToPrivateDocAlert.open(), result else {
            return
        }
        
        do {
            var moves: [(URL, URL)] = [];
            moves.append((
                URL(fileURLWithPath: appInfo.bundlePath()),
                LCPath.bundlePath.appendingPathComponent(appInfo.relativeBundlePath)
            ))
            for container in model.uiContainers {
                if container.storageBookMark != nil {
                    continue
                }
                moves.append((
                    LCPath.lcGroupDataPath.appendingPathComponent(container.folderName),
                    LCPath.dataPath.appendingPathComponent(container.folderName)
                ))
            }
            if let tweakFolder = appInfo.tweakFolder, tweakFolder.count > 0 {
                moves.append((
                    LCPath.lcGroupTweakPath.appendingPathComponent(tweakFolder),
                    LCPath.tweakPath.appendingPathComponent(tweakFolder)
                ))
            }
            
            try LCUtils.moveFilesAtomicallyAfterPreflight(moves)
            
            for container in model.uiContainers {
                if container.storageBookMark != nil {
                    continue
                }
                sharedModel.appDataFolderNames.append(container.folderName)
            }
            if let tweakFolder = appInfo.tweakFolder, tweakFolder.count > 0 {
                sharedModel.tweakFolderNames.append(tweakFolder)
                model.uiTweakFolder = tweakFolder
            }
            
            appInfo.setBundlePath(LCPath.bundlePath.appendingPathComponent(appInfo.relativeBundlePath).path)
            appInfo.isShared = false
            model.uiIsShared = false
            for container in model.uiContainers {
                container.isShared = false
            }
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
        
    }
    
    func loadSupportedLanguages() {
        do {
            try model.loadSupportedLanguages()
        } catch {
            errorShow = true
            errorInfo = error.localizedDescription
            return
        }
    }
    
    func toggleHidden() async {
        await model.toggleHidden()
    }
    
    func forceResign() async {
        if model.uiDontSign {
            guard let result = await signUnsignedAlert.open(), result else {
                return
            }
            model.uiDontSign = false
        }
        
        do {
            try await model.forceResign()
        } catch {
            errorInfo = error.localizedDescription
            errorShow = true
        }
    }
    
    func formatDate(date: Date?) -> String {
        guard let date else {
            return "lc.common.unknown".loc
        }
        
        let formatter1 = DateFormatter()
        formatter1.dateStyle = .short
        formatter1.timeStyle = .medium
        return formatter1.string(from: date)
    
    }
}



extension LCAppSettingsView : LCContainerViewDelegate {
    func getBundleId() -> String {
        return model.appInfo.bundleIdentifier()!
    }
    
    func unbindContainer(container: LCContainer) {
        model.uiContainers.removeAll { c in
            c === container
        }
        
        // if the deleted container is the default one, we change to another one
        if container.folderName == model.uiDefaultDataFolder && !model.uiContainers.isEmpty{
            setDefaultContainer(container: model.uiContainers[0])
        }
        // if the deleted container is the selected one, we change to the default one
        if model.uiSelectedContainer === container && !model.uiContainers.isEmpty {
            for container in model.uiContainers {
                if container.folderName == model.uiDefaultDataFolder {
                    model.uiSelectedContainer = container
                    break
                }
            }
        }
        
        if model.uiContainers.isEmpty {
            model.uiSelectedContainer = nil
            model.uiDefaultDataFolder = nil
            appInfo.dataUUID = nil
        }
        appInfo.containers = model.uiContainers
    }
    
    func setDefaultContainer(container newDefaultContainer: LCContainer ) {
        if model.uiSelectedContainer?.folderName == model.uiDefaultDataFolder {
            model.uiSelectedContainer = newDefaultContainer
        }
        
        appInfo.dataUUID = newDefaultContainer.folderName
        model.uiDefaultDataFolder = newDefaultContainer.folderName
    }
    
    func saveContainer(container: LCContainer) {
        container.makeLCContainerInfoPlist(appIdentifier: appInfo.bundleIdentifier()!, keychainGroupId: container.keychainGroupId)
        appInfo.containers = model.uiContainers
        model.objectWillChange.send()
    }
    
    func getSettingsBundle() -> Bundle? {
        return Bundle(url: URL(fileURLWithPath: appInfo.bundlePath()).appendingPathComponent("Settings.bundle"))
    }
    
    func getContainerURL(container: LCContainer) -> URL {
        let preferencesFolderUrl = container.containerURL.appendingPathComponent("Library/Preferences")
        let fm = FileManager.default
        do {
            let doExist = fm.fileExists(atPath: preferencesFolderUrl.path)
            if !doExist {
                try fm.createDirectory(at: preferencesFolderUrl, withIntermediateDirectories: true)
            }

        } catch {
            errorInfo = "Cannot create Library/Preferences folder!".loc
            errorShow = true
        }
        return container.containerURL
    }
    
}

extension LCAppSettingsView : LCSelectContainerViewDelegate {
    func addContainers(containers: Set<String>) {
        if containers.count + model.uiContainers.count > SharedModel.keychainAccessGroupCount {
            errorInfo = "lc.container.tooMuchContainers".loc
            errorShow = true
            return
        }
        
        for folderName in containers {
            let newContainer = LCContainer(folderName: folderName, name: folderName, isShared: false)
            newContainer.loadName()
            if newContainer.keychainGroupId == -1 {
                // assign keychain group for old containers
                var keychainGroupSet : Set<Int> = Set(minimumCapacity: SharedModel.keychainAccessGroupCount)
                for i in 0..<SharedModel.keychainAccessGroupCount {
                    keychainGroupSet.insert(i)
                }
                for container in model.uiContainers {
                    keychainGroupSet.remove(container.keychainGroupId)
                }
                guard let freeKeyChainGroup = keychainGroupSet.randomElement() else {
                    errorInfo = "lc.container.notEnoughKeychainGroup".loc
                    errorShow = true
                    return
                }
                newContainer.makeLCContainerInfoPlist(appIdentifier: appInfo.bundleIdentifier()!, keychainGroupId: freeKeyChainGroup)
            }

            
            model.uiContainers.append(newContainer)
            if model.uiSelectedContainer == nil {
                model.uiSelectedContainer = newContainer;
            }
            if model.uiDefaultDataFolder == nil {
                model.uiDefaultDataFolder = folderName
                appInfo.dataUUID = folderName
            }


        }
        appInfo.containers = model.uiContainers;

    }
}


/// The language list pushed from the Language row: an inline picker over the
/// app's own supported languages (or a spinner while they are read).
private struct LCAppLanguagePickerView: View {
    @ObservedObject var model: LCAppModel
    let reload: () -> Void

    var body: some View {
        Group {
            if let supportedLanguage = model.supportedLanguages {
                List {
                    Picker("lc.common.language".loc, selection: $model.uiSelectedLanguage) {
                        Text("lc.common.auto".loc).tag("")
                        ForEach(supportedLanguage, id: \.self) { language in
                            if language != "Base" {
                                VStack(alignment: .leading) {
                                    Text(Locale(identifier: language).localizedString(forIdentifier: language) ?? language)
                                    Text("\(Locale.current.localizedString(forIdentifier: language) ?? "") - \(language)")
                                        .font(LCFont.caption)
                                        .foregroundStyle(LCTheme.secondaryLabel)
                                }
                                .tag(language)
                            }
                        }
                    }
                    .pickerStyle(.inline)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .lcPageBackground()
            } else {
                VStack(spacing: LCTheme.s3) {
                    ProgressView()
                    Text("lc.common.loading".loc)
                        .font(LCFont.caption)
                        .foregroundStyle(LCTheme.secondaryLabel)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .lcPageBackground()
                .onAppear {
                    reload()
                }
            }
        }
        .navigationTitle("lc.common.language".loc)
        .navigationBarTitleDisplayMode(.inline)
    }
}
