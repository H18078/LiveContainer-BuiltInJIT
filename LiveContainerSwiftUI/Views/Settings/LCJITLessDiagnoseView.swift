//
//  LCJITLessDiagnose.swift
//  LiveContainerSwiftUI
//
//  Created by s s on 2024/12/19.
//
import SwiftUI

struct LCEntitlementView : View {
    @State var isLiveProcess: Bool
    @State var loaded = false
    @State var entitlementReadSuccess = false
    
    @State var teamId : String?
    @State var getTaskAllow = false
    @State var keyChainAccessGroup = false
    @State var correctBundleId : String?
    @State var isBundleIdCorrect = false
    @State var appGroup = false
    
    @State var entitlementContent = "Failed to Load Entitlement."
    
    var body: some View {
        if loaded {
            LCPage(spacing: LCTheme.s6) {
                LCSection {
                    LCRowGroup {
                        if !isLiveProcess {
                            LCRow(title: "lc.jitlessDiag.bundleId".loc) {
                                Text(Bundle.main.bundleIdentifier ?? "lc.common.unknown".loc)
                                    .font(.subheadline)
                                    .foregroundStyle(entitlementReadSuccess && teamId != nil ? (isBundleIdCorrect ? LCTheme.success : LCTheme.destructive) : LCTheme.secondaryLabel)
                                    .textSelection(.enabled)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                        }
                        if entitlementReadSuccess {
                            if !isLiveProcess && !isBundleIdCorrect && teamId != nil {
                                LCRow(title: "lc.jitlessDiag.bundleIdExpected".loc) {
                                    Text(correctBundleId ?? "lc.common.unknown".loc).font(.subheadline).foregroundStyle(LCTheme.secondaryLabel)
                                }
                                LCDivider(leadingInset: LCTheme.cardPadding)
                            }
                            LCRow(title: "lc.jitlessDiag.teamId".loc) {
                                Text(teamId ?? "lc.common.unknown".loc).font(.subheadline).foregroundStyle(LCTheme.secondaryLabel)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "get-task-allow") {
                                LCYesNoText(getTaskAllow)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "com.apple.security.application-groups \("lc.common.correct".loc)") {
                                LCYesNoText(appGroup)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "keychain-access-groups \("lc.common.correct".loc)") {
                                LCYesNoText(keyChainAccessGroup)
                            }
                        }
                    }
                }

                LCSection {
                    LCRowGroup {
                        Button {
                            UIPasteboard.general.string = entitlementContent
                        } label: {
                            LCRow(title: "lc.common.copy".loc, systemImage: "doc.on.doc")
                        }
                        .buttonStyle(.plain)
                    }
                    LCCard {
                        Text(entitlementContent)
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(LCTheme.secondaryLabel)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle(isLiveProcess ? "LiveProcess Entitlements" : "LiveContainer Entitlements")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            VStack(spacing: LCTheme.s3) {
                ProgressView()
                Text("lc.common.loading".loc)
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .lcPageBackground()
            .onAppear() {
                onAppear()
            }
        }
    }
    
    func onAppear() {
        if loaded {
            return
        }
        
        defer {
            loaded = true
        }
        
        let executablePath: String?
        
        if !isLiveProcess {
            executablePath = Bundle.main.executablePath
        } else {
            executablePath = Bundle.main.builtInPlugInsURL?.appendingPathComponent("LiveProcess.appex/LiveProcess").path
            if let executablePath, !FileManager.default.fileExists(atPath: executablePath) {
                entitlementContent = "LiveProcess is not installed."
                return
            }
        }

        guard let entitlementXML = getExecutableEntitlementXML(executablePath) else {
            entitlementContent = "Failed to load entitlement."
            return
        }
        entitlementContent = entitlementXML
        
        var format = PropertyListSerialization.PropertyListFormat.xml
        guard let entitlementDict = try? PropertyListSerialization.propertyList(from: entitlementXML.data(using: .utf8) ?? Data(), format: &format) as? [String : AnyObject] else {
            return
        }
        entitlementReadSuccess = true
        let entitlementTeamId = entitlementDict["com.apple.developer.team-identifier"] as? String
        teamId = entitlementTeamId
        if let entitlementTeamId {
            if let appGroups = entitlementDict["com.apple.security.application-groups"] as? Array<String> {
                if appGroups.count > 0 {
                    appGroup = true
                }
            }
            if let keyChainAccessGroups = entitlementDict["keychain-access-groups"] as? Array<String> {
                var notFound = true
                if keyChainAccessGroups.contains("\(entitlementTeamId).com.kdt.livecontainer.shared") {
                    notFound = false
                    for i in 1..<SharedModel.keychainAccessGroupCount {
                        if !keyChainAccessGroups.contains("\(entitlementTeamId).com.kdt.livecontainer.shared.\(i)") {
                            notFound = true
                            continue
                        }
                    }
                }
                keyChainAccessGroup = !notFound
            }
        }
        if let appIdentifier = entitlementDict["application-identifier"] as? String, appIdentifier.count > 11 {
            let startIndex = appIdentifier.index(appIdentifier.startIndex, offsetBy: 11)
            correctBundleId = String(appIdentifier[startIndex...])
            if let bundleId = Bundle.main.bundleIdentifier {
                isBundleIdCorrect = bundleId == correctBundleId
            }
        }
        
        getTaskAllow = entitlementDict["get-task-allow"] as? Bool ?? false

    }
    
}

struct LCJITLessDiagnoseView : View {
    @State var loaded = false
    @State var appGroupId = "Unknown"
    @State var appGroupIdColor : Color = .gray
    @State var store : Store = .SideStore
    @State var certificateDataFound = false
    @State var certificatePasswordFound = false
    @State var appGroupAccessible = false
    @State var certTeamId : String?
    @State var expectedTeamId : String?
    @State var certLastUpdateDateStr : String? = nil
    @State var certificateStatus : Int = -1
    @State var certificateValidateUntil : String? = nil
    
    @State var isJITLessTestInProgress = false
    
    @State var errorShow = false
    @State var errorInfo = ""
    @State var successShow = false
    @State var successInfo = ""
    
    @EnvironmentObject private var sharedModel : SharedModel
    
    let storeName = LCUtils.getStoreName()
    
    var body: some View {
        if loaded {
            LCPage(spacing: LCTheme.s6) {
                LCSection {
                    StatusTimeline(steps: diagnoseSteps)
                }

                LCSection {
                    LCRowGroup {
                        LCRow(title: "lc.jitlessDiag.bundleId".loc) {
                            Text(Bundle.main.bundleIdentifier ?? "lc.common.unknown".loc)
                                .font(.subheadline)
                                .foregroundStyle(LCTheme.secondaryLabel)
                                .textSelection(.enabled)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.jitlessDiag.appGroupId".loc) {
                            Text(appGroupId)
                                .font(.subheadline)
                                .foregroundStyle(appGroupIdColor)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.jitlessDiag.appGroupAccessible".loc) {
                            LCYesNoText(appGroupAccessible)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.jitlessDiag.store".loc) {
                            Text(storeNameText)
                                .font(.subheadline)
                                .foregroundStyle(LCTheme.secondaryLabel)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCNavLink(title: "LiveContainer Entitlements".loc, systemImage: "doc.text.magnifyingglass") {
                            LCEntitlementView(isLiveProcess: false)
                        }
                        if sharedModel.multiLCStatus == 0 {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCNavLink(title: "LiveProcess Entitlements".loc, systemImage: "doc.text.magnifyingglass") {
                                LCEntitlementView(isLiveProcess: true)
                            }
                        }
                    }
                }

                LCSection {
                    LCRowGroup {
                        LCRow(title: "lc.jitlessDiag.certDataFound".loc) {
                            LCYesNoText(certificateDataFound)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.jitlessDiag.certPassFound".loc) {
                            LCYesNoText(certificatePasswordFound)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LCRow(title: "lc.jitlessDiag.certLastUpdate".loc) {
                            if let certLastUpdateDateStr {
                                Text(certLastUpdateDateStr).font(.subheadline).foregroundStyle(LCTheme.success)
                            } else {
                                Text("lc.common.unknown".loc).font(.subheadline).foregroundStyle(LCTheme.destructive)
                            }
                        }
                        if certificateDataFound && certTeamId != nil && certTeamId != expectedTeamId {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "lc.jitlessDiag.expectedTeamId".loc) {
                                Text(expectedTeamId ?? "lc.common.unknown".loc).font(.subheadline).foregroundStyle(LCTheme.secondaryLabel)
                            }
                        }
                        if certificateDataFound {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "lc.jitlessDiag.certTeamId".loc) {
                                Text(certTeamId ?? "lc.common.unknown".loc)
                                    .font(.subheadline)
                                    .foregroundStyle(certTeamId != nil && certTeamId == expectedTeamId ? LCTheme.success : LCTheme.destructive)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "lc.jitlessDiag.certificateStatus".loc) {
                                Text(certificateStatus == -1 ? "lc.jitlessDiag.checking".loc : getStatusText(status: certificateStatus))
                                    .font(.subheadline)
                                    .foregroundStyle(certificateStatus == 0 ? LCTheme.success : LCTheme.destructive)
                            }
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LCRow(title: "lc.jitlessDiag.certificateValidateUntil".loc) {
                                Text(certificateValidateUntil ?? "lc.common.unknown".loc)
                                    .font(.subheadline)
                                    .foregroundStyle(certificateStatus == 0 ? LCTheme.success : LCTheme.destructive)
                            }
                        }
                    }
                }

                LCSection {
                    LCRowGroup {
                        Button {
                            testJITLessMode()
                        } label: {
                            LCRow(title: "lc.settings.testJitLess".loc, systemImage: "testtube.2", iconTint: LCTheme.accent) {
                                if isJITLessTestInProgress { ProgressView() }
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(isJITLessTestInProgress)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        Button {
                            getHelp()
                        } label: {
                            LCRow(title: "lc.jitlessDiag.getHelp".loc, systemImage: "questionmark.circle", iconTint: LCTheme.secondaryLabel) {
                                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("lc.settings.jitlessDiagnose".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        onAppear()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .alert("lc.common.error".loc, isPresented: $errorShow){
            } message: {
                Text(errorInfo)
            }
            .alert("lc.common.success".loc, isPresented: $successShow){
            } message: {
                Text(successInfo)
            }
        } else {
            VStack(spacing: LCTheme.s3) {
                ProgressView()
                Text("lc.common.loading".loc)
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .lcPageBackground()
            .onAppear() {
                onAppear()
            }
        }
    }

    /// The three checks the page is about, as a SwiftPieces status timeline.
    private var diagnoseSteps: [StatusTimeline.Step] {
        var steps: [StatusTimeline.Step] = []
        steps.append(.init(
            "lc.jitlessDiag.certDataFound".loc,
            detail: certificateDataFound ? (certificatePasswordFound ? "lc.jitlessDiag.certPassFound".loc : nil) : nil,
            status: certificateDataFound ? .complete : .pending
        ))
        let certStatus: StatusTimeline.Status
        if !certificateDataFound {
            certStatus = .pending
        } else if certificateStatus == -1 {
            certStatus = .current
        } else if certificateStatus == 0 {
            certStatus = .complete
        } else {
            certStatus = .failed
        }
        steps.append(.init(
            "lc.jitlessDiag.certificateStatus".loc,
            detail: certificateValidateUntil ?? certTeamId,
            status: certStatus
        ))
        steps.append(.init(
            "lc.jitlessDiag.appGroupAccessible".loc,
            detail: appGroupId,
            status: appGroupAccessible ? .complete : .failed
        ))
        return steps
    }

    private var storeNameText: String {
        if store == .AltStore { return "AltStore" }
        if store == .SideStore { return "SideStore" }
        if store == .ADP { return "lc.common.ADP".loc }
        return "lc.common.unknown".loc
    }
    
    func onAppear() {
        
        let task = SecTaskCreateFromSelf(nil)
        guard let value = SecTaskCopyValueForEntitlement(task, "com.apple.developer.team-identifier" as CFString, nil), let teamId = value.takeRetainedValue() as? String else {
            errorInfo = "Failed to read com.apple.developer.team-identifier"
            errorShow = true
            return
        }
        expectedTeamId = teamId
        
        if let fetchedAppGroupId = LCSharedUtils.appGroupID() {
            appGroupId = fetchedAppGroupId
            if UserDefaults.sideStoreExist() {
                if fetchedAppGroupId == "group.com.SideStore.SideStore." + teamId {
                    appGroupIdColor = .green
                } else {
                    appGroupIdColor = .orange
                }
            } else {
                appGroupIdColor = .green
            }
        } else {
            appGroupId = "lc.common.unknown".loc
            appGroupIdColor = .red
        }
        
        store = LCUtils.store()
        appGroupAccessible = LCSharedUtils.appGroupPath() != nil
        certificateDataFound = LCUtils.certificateData() != nil
        certificatePasswordFound = LCSharedUtils.certificatePassword() != nil
        if let lastUpdateDate = LCUtils.appGroupUserDefault.object(forKey: "LCCertificateUpdateDate") as? Date {
            let formatter1 = DateFormatter()
            formatter1.dateStyle = .short
            formatter1.timeStyle = .medium
            certLastUpdateDateStr = formatter1.string(from: lastUpdateDate)
        }
        if certificateDataFound {
            validateCertificate()
        }

        loaded = true
    }
    
    func testJITLessMode() {
        if !certificateDataFound {
            errorInfo = "lc.settings.error.certNotImported".loc
            errorShow = true
            return;
        }

        isJITLessTestInProgress = true
        LCUtils.validateJITLessSetup { success, error in
            if success {
                successInfo = "lc.jitlessSetup.success".loc
                successShow = true
            } else {
                errorInfo = "lc.jitlessSetup.error.testLibLoadFailed %@ %@ %@".localizeWithFormat(storeName, storeName, storeName) + "\n" + (error?.localizedDescription ?? "")
                errorShow = true
            }
            isJITLessTestInProgress = false
        }
    
    }
    
    func getHelp() {
        UIApplication.shared.open(URL(string: "https://livecontainer.github.io/docs/faq/jit-less-mode-setup")!)
    }
    
    func validateCertificate() {
        certificateStatus = -1
        certificateValidateUntil = nil
        certTeamId = nil
        LCUtils.validateCertificate { status, date, ou, error in
            certificateStatus = Int(status)
            if let date {
                let formatter = DateFormatter()
                formatter.dateStyle = .short
                formatter.timeStyle = .medium
                certificateValidateUntil = formatter.string(from: date)
            }
            certTeamId = ou
            if let error {
                errorInfo = "\(error.localizedDescription), code: \((error as NSError).code)"
                errorShow = true
            }
        }
    }
    
    func getStatusText(status: Int) -> String {
        switch status {
        case 0:
            return "lc.jitlessDiag.certificateValid".loc
        case 1:
            return "lc.jitlessDiag.certificateRevoked".loc
        default:
            return "lc.common.unknown".loc
        }
    }
}

