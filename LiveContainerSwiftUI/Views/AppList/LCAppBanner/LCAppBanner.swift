//
//  LCAppBanner.swift
//  LiveContainerSwiftUI
//
//  An app card on the home tab: list row or grid tile, drawn in SwiftUI on
//  the design system (LCTheme/LCCard) with SwiftPieces glass on the run
//  control, a SwiftPieces ConfirmSheet for uninstalling and SwiftPieces Toast
//  for the "copied" acknowledgement.
//

import Foundation
import SwiftUI
import UIKit

enum LCAppCardLayout {
    case list
    case grid
}

protocol LCAppBannerDelegate {
    func removeApp(app: LCAppModel)
    func installMdm(data: Data)
    func openNavigationView(view: AnyView)
    func promptForGeneratedIconStyle() async -> GeneratedIconStyle?
}

struct LCAppBanner: View {
    let delegate: LCAppBannerDelegate
    @ObservedObject var model: LCAppModel
    var layout: LCAppCardLayout = .list

    @AppStorage("dynamicColors", store: LCUtils.appGroupUserDefault) private var dynamicColors = true
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) private var darkModeIcon = false
    @EnvironmentObject private var sharedModel: SharedModel

    @State private var errorMessage = ""
    @State private var errorShown = false
    @State private var confirmUninstall = false
    @State private var confirmDeleteData = false
    @State private var shareFile: LCShareFile?
    @State private var copiedShown = false

    init(appModel: LCAppModel, delegate: LCAppBannerDelegate, layout: LCAppCardLayout = .list) {
        _model = ObservedObject(wrappedValue: appModel)
        self.delegate = delegate
        self.layout = layout
    }

    var body: some View {
        Group {
            switch layout {
            case .list: listCard
            case .grid: gridCard
            }
        }
        .contextMenu { menu }
        .confirmSheet(
            isPresented: $confirmUninstall,
            inline: true,
            systemImage: "trash",
            title: "lc.appBanner.confirmUninstallTitle".loc,
            message: "lc.appBanner.confirmUninstallMsg %@".localizeWithFormat(model.displayName),
            confirmTitle: "lc.appBanner.uninstall".loc,
            cancelTitle: "lc.common.cancel".loc,
            isDestructive: true
        ) {
            await performUninstall()
        }
        .confirmSheet(
            isPresented: $confirmDeleteData,
            inline: true,
            systemImage: "folder.badge.minus",
            title: "lc.appBanner.deleteDataTitle".loc,
            message: "lc.appBanner.deleteDataMsg %@".localizeWithFormat(model.displayName),
            confirmTitle: "lc.common.delete".loc,
            cancelTitle: "lc.common.no".loc,
            isDestructive: true
        ) {
            deleteAppData()
        }
        .toast(isPresented: $copiedShown, message: "lc.appBanner.copyLaunchUrl".loc, systemImage: "link", style: .success, duration: 2)
        .alert("lc.common.error".loc, isPresented: $errorShown) {
            Button("lc.common.ok".loc, role: .cancel) {}
            Button("lc.common.copy".loc) { UIPasteboard.general.string = errorMessage }
        } message: {
            Text(errorMessage)
        }
        .sheet(item: $shareFile) { file in
            ActivityViewController(activityItems: [file.url])
        }
    }

    // MARK: - Cards

    private var listCard: some View {
        Group {
            if model.uiIsShared {
                SwipeActionRow(id: model.bundleIdentifier, trailing: [
                    .init("lc.tabView.settings".loc, systemImage: "gear", tint: LCTheme.ink) { openSettings() }
                ], background: .clear) {
                    listCardContent
                }
            } else {
                SwipeActionRow(id: model.bundleIdentifier, trailing: [
                    .init("lc.tabView.settings".loc, systemImage: "gear", tint: LCTheme.ink) { openSettings() },
                    .init("lc.appBanner.uninstall".loc, systemImage: "trash", tint: LCTheme.destructive, role: .destructive) {
                        confirmUninstall = true
                    }
                ], background: .clear) {
                    listCardContent
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous)
                .fill(LCTheme.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous))
        .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 5)
        .overlay(
            RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous)
                .stroke(LCTheme.separator, lineWidth: 0.5)
        )
        .onTapGesture(count: 2) { openSettings() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("lc.tabView.settings".loc)) { openSettings() }
    }

    private var listCardContent: some View {
        HStack(spacing: LCTheme.s3) {
            iconView(size: 56)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(model.displayName)
                        .font(LCFont.cardTitle)
                        .foregroundStyle(LCTheme.label)
                        .lineLimit(1)
                        .layoutPriority(1)
                    badges
                }
                Text("\(model.version) · \(model.bundleIdentifier)")
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
                if !model.uiRemark.isEmpty {
                    Text(model.uiRemark)
                        .font(LCFont.caption)
                        .foregroundStyle(LCTheme.secondaryLabel)
                        .lineLimit(1)
                }
                HStack(spacing: 4) {
                    Image(systemName: "internaldrive")
                        .font(.caption2)
                    Text(model.uiSelectedContainer?.name ?? "lc.appBanner.noDataFolder".loc)
                        .font(.caption)
                        .lineLimit(1)
                }
                .foregroundStyle(LCTheme.tertiaryLabel)
            }
            Spacer(minLength: LCTheme.s1)
            runButton(.capsule)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var gridCard: some View {
        VStack(alignment: .leading, spacing: LCTheme.s2) {
            HStack(alignment: .top, spacing: LCTheme.s2) {
                iconView(size: 52)
                Spacer(minLength: 0)
                runButton(.circle)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.displayName)
                    .font(LCFont.cardTitle)
                    .foregroundStyle(LCTheme.label)
                    .lineLimit(1)
                Text("\(model.version) · \(model.bundleIdentifier)")
                    .font(.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
            }
            if hasBadges {
                badges
                    .padding(.top, 2)
            }
            Text(model.uiSelectedContainer?.name ?? "lc.appBanner.noDataFolder".loc)
                .font(.caption2)
                .foregroundStyle(LCTheme.tertiaryLabel)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 158, alignment: .topLeading)
        .background(gridCardBackground)
        .contentShape(RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous))
        .onTapGesture(count: 2) { openSettings() }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("lc.tabView.settings".loc)) { openSettings() }
    }

    private func iconView(size: CGFloat) -> some View {
        Image(uiImage: model.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .accessibilityHidden(true)
    }

    /// The grid tile: the theme's surface card, washed with the app icon's hue
    /// when "dynamic colours" is on.
    private var gridCardBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous)
                .fill(LCTheme.surface)
            if let wash = washColor {
                LinearGradient(
                    colors: [wash.opacity(0.20), wash.opacity(0.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .clipShape(RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous))
            }
            RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous)
                .stroke(LCTheme.separator, lineWidth: 0.5)
        }
        .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 5)
    }

    /// The app icon's hue: the wash on the grid tile when "dynamic colours" is
    /// on. Nil when the setting is off.
    private var washColor: Color? {
        guard dynamicColors else { return nil }
        guard let uiColor = LCAppIconColor.mainColor(for: model.appInfo, darkModeIcon: darkModeIcon) else { return nil }
        return Color(uiColor: uiColor)
    }

    // MARK: - Badges

    private var hasBadges: Bool {
        model.uiIsShared || (model.uiIsJITNeeded && !model.uiIs32bit) || model.uiIs32bit || (model.uiIsLocked && !model.uiIsHidden)
    }

    @ViewBuilder private var badges: some View {
        if model.uiIsShared {
            LCBadge(systemImage: "arrowshape.turn.up.left.fill", tint: LCTheme.accent)
        }
        if model.uiIsJITNeeded && !model.uiIs32bit {
            LCBadge(systemImage: "bolt.fill", tint: LCTheme.warning)
        }
        if model.uiIs32bit {
            LCBadge("32", tint: LCTheme.secondaryLabel)
        }
        if model.uiIsLocked && !model.uiIsHidden {
            LCBadge(systemImage: "lock.fill", tint: LCTheme.warning)
        }
    }

    // MARK: - Run control

    private enum RunButtonKind { case capsule, circle }

    @ViewBuilder private func runButton(_ kind: RunButtonKind) -> some View {
        Button {
            runApp()
        } label: {
            Group {
                if model.isSigningInProgress {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                            .tint(LCTheme.onInk)
                        if kind == .capsule {
                            Text("\(Int((model.signProgress * 100).rounded()))%")
                                .font(.footnote.weight(.semibold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                } else if kind == .capsule {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                        Text("lc.appBanner.run".loc)
                    }
                    .font(.subheadline.weight(.semibold))
                } else {
                    Image(systemName: "play.fill")
                        .font(.footnote.weight(.bold))
                        .frame(width: 38, height: 38)
                }
            }
            .foregroundStyle(LCTheme.onInk)
            .padding(.horizontal, kind == .capsule ? 14 : 0)
            .frame(minHeight: 38)
            .lcGlassChip(kind == .capsule ? .capsule : .circle, tint: LCTheme.ink)
            .padding(3)
            .contentShape(Rectangle())
            .opacity(model.isAppRunning ? 0.4 : 1)
        }
        .buttonStyle(.plain)
        .disabled(model.isAppRunning)
        .accessibilityLabel("lc.appBanner.run".loc)
    }

    // MARK: - Context menu

    @ViewBuilder private var menu: some View {
        if model.uiContainers.count > 1 {
            ForEach(model.uiContainers, id: \.self) { container in
                Button {
                    model.uiSelectedContainer = container
                } label: {
                    if container == model.uiSelectedContainer {
                        Label(container.name, systemImage: "checkmark")
                    } else {
                        Text(container.name)
                    }
                }
            }
            Divider()
        }
        if !model.uiIsShared, model.uiSelectedContainer != nil {
            Button {
                openDataFolder()
            } label: {
                Label("lc.appBanner.openDataFolder".loc, systemImage: "folder")
            }
        }
        Button {
            let multitask = !model.shouldLaunchInMultitaskMode
            runApp(multitask: multitask)
        } label: {
            Label(model.shouldLaunchInMultitaskMode ? "lc.appBanner.run".loc : "lc.appBanner.multitask".loc,
                  systemImage: model.shouldLaunchInMultitaskMode ? "play.fill" : "macwindow.badge.plus")
        }
        Menu {
            Button {
                copyLaunchUrl()
            } label: {
                Label("lc.appBanner.copyLaunchUrl".loc, systemImage: "link")
            }
            Button {
                Task { await saveIcon() }
            } label: {
                Label("lc.appBanner.saveAppIcon".loc, systemImage: "square.and.arrow.down")
            }
            Button {
                Task { await createAppClip() }
            } label: {
                Label("lc.appBanner.createAppClip".loc, systemImage: "appclip")
            }
        } label: {
            Label("lc.appBanner.addToHomeScreen".loc, systemImage: "plus.app")
        }
        Button {
            openSettings()
        } label: {
            Label("lc.tabView.settings".loc, systemImage: "gear")
        }
        if !model.uiIsShared {
            Divider()
            Button(role: .destructive) {
                confirmUninstall = true
            } label: {
                Label("lc.appBanner.uninstall".loc, systemImage: "trash")
            }
        }
    }

    // MARK: - Actions

    private func runApp(multitask: Bool? = nil) {
        if let folder = model.uiSelectedContainer?.folderName, MultitaskManager.isUsing(container: folder) {
            var found = false
            if #available(iOS 16.1, *) {
                found = MultitaskWindowManager.openExistingAppWindow(dataUUID: folder)
            }
            if !found {
                found = MultitaskDockManager.shared.bringMultitaskViewToFront(uuid: folder)
            }
            if found { return }
        }
        Task {
            if model.appInfo.isLocked && !sharedModel.isHiddenAppUnlocked {
                do {
                    guard try await LCUtils.authenticateUser() else { return }
                } catch {
                    await MainActor.run { showError(error.localizedDescription) }
                    return
                }
            }
            do {
                try await model.runApp(multitask: multitask)
            } catch {
                await MainActor.run { showError(error.localizedDescription) }
            }
        }
    }

    private func openSettings() {
        delegate.openNavigationView(view: AnyView(LCAppSettingsView(model: model)))
    }

    private func openDataFolder() {
        guard let folderName = model.uiSelectedContainer?.folderName,
              let url = URL(string: "shareddocuments://\(LCPath.dataPath.path)/\(folderName)") else { return }
        UIApplication.shared.open(url)
    }

    private func performUninstall() async {
        let containers = model.appInfo.containers
        do {
            guard let bundlePath = model.appInfo.bundlePath() else { throw CocoaError(.fileNoSuchFile) }
            try FileManager.default.removeItem(atPath: bundlePath)
            await MainActor.run { delegate.removeApp(app: model) }
            if !containers.isEmpty {
                // Let the first card finish leaving before asking about data.
                try? await Task.sleep(for: .milliseconds(550))
                await MainActor.run { confirmDeleteData = true }
            }
        } catch {
            await MainActor.run { showError(error.localizedDescription) }
        }
    }

    private func deleteAppData() {
        let fileManager = FileManager.default
        for container in model.appInfo.containers {
            let dataUUID = container.folderName
            try? fileManager.removeItem(at: LCPath.dataPath.appendingPathComponent(dataUUID))
            LCUtils.removeAppKeychain(dataUUID: dataUUID)
            DataManager.shared.model.appDataFolderNames.removeAll { $0 == dataUUID }
        }
    }

    private func copyLaunchUrl() {
        guard let relativeBundlePath = model.appInfo.relativeBundlePath else { return }
        if let folderName = model.uiSelectedContainer?.folderName {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)&container-folder-name=\(folderName)"
        } else {
            UIPasteboard.general.string = "livecontainer://livecontainer-launch?bundle-name=\(relativeBundlePath)"
        }
        copiedShown = true
    }

    private func createAppClip() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else { return }
        do {
            guard let profile = model.appInfo.generateWebClipConfig(
                withContainerId: model.uiSelectedContainer?.folderName,
                iconStyle: style
            ) else { throw CocoaError(.propertyListWriteInvalid) }
            let data = try PropertyListSerialization.data(fromPropertyList: profile, format: .xml, options: 0)
            await MainActor.run { delegate.installMdm(data: data) }
        } catch {
            await MainActor.run { showError(error.localizedDescription) }
        }
    }

    private func saveIcon() async {
        guard let style = await delegate.promptForGeneratedIconStyle() else { return }
        do {
            guard let image = model.appInfo.generateLiveContainerWrappedIcon(with: style),
                  let imageData = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
            let rawName = model.appInfo.displayName() ?? model.displayName
            let fileName = rawName.replacingOccurrences(of: "/", with: "_")
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileName) Icon.png")
            try imageData.write(to: url, options: .atomic)
            await MainActor.run { shareFile = LCShareFile(url: url) }
        } catch {
            await MainActor.run { showError(error.localizedDescription) }
        }
    }

    private func showError(_ message: String) {
        errorMessage = message
        errorShown = true
    }
}
