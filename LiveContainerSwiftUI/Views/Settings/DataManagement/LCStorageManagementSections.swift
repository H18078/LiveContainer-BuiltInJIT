import SwiftUI

// MARK: - Summary

private enum LCStorageSummaryCategory: CaseIterable {
    case appBundle
    case containers
    case appGroup
    case tweaks
    case temporaryFiles
    case other

    var title: String {
        switch self {
        case .appBundle: return "lc.storage.appBundle".loc
        case .containers: return "lc.storage.containers".loc
        case .appGroup: return "lc.storage.appGroupData".loc
        case .tweaks: return "lc.storage.tweaks".loc
        case .temporaryFiles: return "lc.storage.temporaryFiles".loc
        case .other: return "lc.storage.other".loc
        }
    }

    /// One colour family, read as a scale from the accent to quiet grey.
    var color: Color {
        switch self {
        case .appBundle: return LCTheme.accent
        case .containers: return LCTheme.success
        case .appGroup: return LCTheme.warning
        case .tweaks: return LCTheme.accent.opacity(0.55)
        case .temporaryFiles: return LCTheme.destructive
        case .other: return LCTheme.tertiaryLabel
        }
    }
}

private struct LCStorageSummaryDisplayItem: Identifiable {
    let category: LCStorageSummaryCategory
    let size: Int64

    var id: LCStorageSummaryCategory { category }
    var title: String { category.title }
    var color: Color { category.color }
}

private struct LCStorageSummaryBarView: View {
    let items: [LCStorageSummaryDisplayItem]

    private var totalSize: Int64 {
        items.reduce(0) { $0 + $1.size }
    }

    var body: some View {
        if totalSize > 0 {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(items) { item in
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(item.color)
                            .frame(width: segmentWidth(for: item, totalWidth: geometry.size.width))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            .accessibilityHidden(true)
        }
    }

    private func segmentWidth(for item: LCStorageSummaryDisplayItem, totalWidth: CGFloat) -> CGFloat {
        guard totalSize > 0 else { return 0 }
        let spacing: CGFloat = 2
        let totalSpacing = max(0, CGFloat(items.count - 1) * spacing)
        let availableWidth = max(0, totalWidth - totalSpacing)
        return max(0, availableWidth * CGFloat(item.size) / CGFloat(totalSize))
    }
}

struct LCStorageSummarySection: View {
    let breakdown: LCStorageBreakdown?
    let isCalculating: Bool
    let errorInfo: String?

    var body: some View {
        LCSection(title: "lc.storage.totalStorage".loc) {
            LCCard {
                VStack(alignment: .leading, spacing: LCTheme.s4) {
                    if isCalculating && breakdown == nil {
                        HStack(spacing: LCTheme.s3) {
                            ProgressView()
                            Text("lc.storage.calculating".loc)
                                .font(LCFont.caption)
                                .foregroundStyle(LCTheme.secondaryLabel)
                        }
                    }

                    if let breakdown {
                        Text(formatStorageSize(breakdown.totalSize))
                            .font(LCFont.metric)
                            .foregroundStyle(LCTheme.label)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                    } else if !isCalculating {
                        Text("lc.common.unknown".loc)
                            .font(LCFont.metric)
                            .foregroundStyle(LCTheme.secondaryLabel)
                    }

                    if let errorInfo {
                        Text(errorInfo)
                            .font(LCFont.caption)
                            .foregroundStyle(LCTheme.destructive)
                    }

                    if let breakdown {
                        let displayItems = self.displayItems
                        if !displayItems.isEmpty {
                            LCStorageSummaryBarView(items: displayItems)
                            VStack(spacing: 0) {
                                ForEach(Array(displayItems.enumerated()), id: \.element.id) { index, item in
                                    storageRow(title: item.title, size: item.size, color: item.color)
                                    if index != displayItems.count - 1 {
                                        Rectangle()
                                            .fill(LCTheme.separator)
                                            .frame(height: 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var displayItems: [LCStorageSummaryDisplayItem] {
        guard let breakdown else { return [] }
        var items: [LCStorageSummaryDisplayItem] = []
        let entries: [(LCStorageSummaryCategory, Int64)] = [
            (.appBundle, breakdown.appBundleSize),
            (.containers, breakdown.containersSize),
            (.temporaryFiles, breakdown.temporaryFilesSize),
            (.appGroup, breakdown.appGroupSize),
            (.tweaks, breakdown.tweaksSize),
            (.other, breakdown.otherSize),
        ]
        for (category, size) in entries where size > 0 {
            items.append(LCStorageSummaryDisplayItem(category: category, size: size))
        }
        return items
    }

    private func storageRow(title: String, size: Int64, color: Color) -> some View {
        HStack(spacing: LCTheme.s3) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(LCTheme.label)
            Spacer(minLength: LCTheme.s3)
            Text(formatStorageSize(size))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(LCTheme.secondaryLabel)
        }
        .padding(.vertical, 8)
    }
}

// MARK: - Installed apps

struct LCInstalledAppsSection: View {
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false
    let breakdown: LCStorageBreakdown?

    var body: some View {
        LCSection(title: "lc.storage.installedApps".loc) {
            LCRowGroup {
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let breakdown {
            if breakdown.appItems.isEmpty {
                LCRow(title: "lc.storage.noAppStorageData".loc)
                    .foregroundStyle(LCTheme.secondaryLabel)
            } else {
                ForEach(Array(breakdown.appItems.enumerated()), id: \.element.id) { index, appItem in
                    appRow(appItem)
                    if index != breakdown.appItems.count - 1 {
                        LCDivider()
                    }
                }
            }
        } else {
            LCRow(title: "lc.storage.calculating".loc, systemImage: "hourglass") {
                ProgressView()
            }
        }
    }

    private func appRow(_ appItem: LCAppStorageItem) -> some View {
        NavigationLink {
            LCAppStorageDetailView(appItem: appItem)
        } label: {
            HStack(spacing: LCTheme.s3) {
                Image(uiImage: appItem.appModel.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 40 * 0.225, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(appItem.appModel.displayName)
                        .font(LCFont.cardTitle)
                        .foregroundStyle(LCTheme.label)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if let lastUsedAt = appItem.appModel.appInfo.lastLaunched {
                        Text("lc.appList.sort.lastLaunched".loc + ": " + formatStorageDate(lastUsedAt))
                            .font(LCFont.caption)
                            .foregroundStyle(LCTheme.secondaryLabel)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                Spacer(minLength: LCTheme.s2)
                Text(formatStorageSize(appItem.totalSize))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
                    .layoutPriority(1)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LCTheme.tertiaryLabel)
            }
            .padding(.horizontal, LCTheme.cardPadding)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct LCAppStorageSummaryHeaderView: View {
    let appItem: LCAppStorageItem

    @ScaledMetric(relativeTo: .title) private var iconSize: CGFloat = 58
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false

    var body: some View {
        HStack(alignment: .center, spacing: LCTheme.s3) {
            Image(uiImage: appItem.appModel.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: iconSize, height: iconSize)
                .clipShape(RoundedRectangle(cornerRadius: iconSize * 0.225, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(appItem.appModel.displayName)
                    .font(LCFont.cardTitle)
                    .foregroundStyle(LCTheme.label)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(appItem.appModel.version)
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
                if let bundleIdentifier = appItem.appModel.appInfo.bundleIdentifier() {
                    Text(bundleIdentifier)
                        .font(.caption)
                        .foregroundStyle(LCTheme.tertiaryLabel)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct LCAppStorageDetailView: View {
    let appItem: LCAppStorageItem

    var body: some View {
        LCPage(spacing: LCTheme.s6) {
            LCSection {
                LCCard {
                    LCAppStorageSummaryHeaderView(appItem: appItem)
                }
            }

            LCSection {
                LCRowGroup {
                    if let bundleSize = appItem.bundleSize {
                        LCRow(title: "lc.storage.appBundle".loc) {
                            Text(formatStorageSize(bundleSize))
                                .font(.subheadline.monospacedDigit())
                                .strikethrough(appItem.appModel.appInfo is BuiltInSideStoreAppInfo)
                                .foregroundStyle(LCTheme.secondaryLabel)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                    }
                    LCRow(title: "lc.storage.containers".loc) {
                        Text(formatStorageSize(appItem.containersSize))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(LCTheme.secondaryLabel)
                    }
                }
            }

            if !appItem.containerDetails.isEmpty {
                LCSection(title: "lc.storage.containers".loc) {
                    LCRowGroup {
                        ForEach(Array(appItem.containerDetails.enumerated()), id: \.element.id) { index, container in
                            LCRow(title: container.name) {
                                Text(formatStorageSize(container.size))
                                    .font(.subheadline.monospacedDigit())
                                    .strikethrough(container.isExternalContainer)
                                    .foregroundStyle(LCTheme.secondaryLabel)
                            }
                            if index != appItem.containerDetails.count - 1 {
                                LCDivider(leadingInset: LCTheme.cardPadding)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(appItem.appModel.displayName)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private func formatStorageDate(_ date: Date) -> String {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .none
    return formatter.string(from: date)
}

private func formatStorageSize(_ size: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
}
