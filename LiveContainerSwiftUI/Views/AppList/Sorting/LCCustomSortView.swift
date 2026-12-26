//
//  LCCustomSortView.swift
//  LiveContainerSwiftUI
//
//  Created by boa-z on 2025/6/21.
//
import SwiftUI
import Combine

struct LCCustomSortView: View {
    @EnvironmentObject private var sharedModel: SharedModel
    @Environment(\.presentationMode) var presentationMode
    @AppStorage("darkModeIcon", store: LCUtils.appGroupUserDefault) var darkModeIcon = false
    
    // Local state for editing without modifying shared model
    @State private var localApps: [LCAppModel] = []
    @State private var localHiddenApps: [LCAppModel] = []
    
    var body: some View {
        NavigationStack {
            List {
                if !localApps.isEmpty {
                    Section {
                        ForEach(localApps, id: \.self) { app in
                            sortRow(app)
                        }
                        .onMove { source, destination in
                            localApps.move(fromOffsets: source, toOffset: destination)
                        }
                    } header: {
                        Text("lc.appList.myApps".loc)
                    }
                }

                if sharedModel.isHiddenAppUnlocked && !localHiddenApps.isEmpty {
                    Section {
                        ForEach(localHiddenApps, id: \.self) { app in
                            sortRow(app)
                        }
                        .onMove { source, destination in
                            localHiddenApps.move(fromOffsets: source, toOffset: destination)
                        }
                    } header: {
                        Text("lc.appList.hiddenApps".loc)
                    }
                }

                Section {
                    Button {
                        resetToAlphabetical()
                    } label: {
                        Label("lc.common.reset".loc, systemImage: "arrow.counterclockwise")
                            .foregroundStyle(LCTheme.warning)
                    }
                } footer: {
                    Text("lc.appList.sort.customSortResetTip".loc)
                        .font(LCFont.caption)
                        .foregroundStyle(LCTheme.secondaryLabel)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .lcPageBackground()
            .navigationTitle("lc.appList.sort.custom".loc)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("lc.common.cancel".loc) {
                        cancelChanges()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("lc.common.done".loc) {
                        saveChanges()
                    }
                    .fontWeight(.semibold)
                }
            }
            .environment(\.editMode, .constant(.active))
        }
        .onAppear {
            initializeLocalState()
        }
    }

    private func sortRow(_ app: LCAppModel) -> some View {
        HStack(spacing: LCTheme.s3) {
            Image(uiImage: app.appInfo.iconIsDarkIcon(darkModeIcon) ?? UIImage())
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 44 * 0.225, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.appInfo.displayName())
                    .font(LCFont.cardTitle)
                    .foregroundStyle(LCTheme.label)
                    .lineLimit(1)
                Text("\(app.appInfo.version() ?? "?") · \(app.appInfo.bundleIdentifier() ?? "?")")
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .lineLimit(1)
                Text(app.uiSelectedContainer?.name ?? "lc.appBanner.noDataFolder".loc)
                    .font(.caption2)
                    .foregroundStyle(LCTheme.tertiaryLabel)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .listRowBackground(LCTheme.surface)
    }

    // MARK: - Private Methods

    private func initializeLocalState() {
        let manager = LCAppSortManager.shared
        self.localApps = manager.getSortedApps(sharedModel.apps, sortType: .custom, customSortOrder: manager.customSortOrder)
        self.localHiddenApps = manager.getSortedApps(sharedModel.hiddenApps, sortType: .custom, customSortOrder: manager.customSortOrder)
    }
    
    private func resetToAlphabetical() {
        self.localApps.sort { $0.appInfo.displayName().localizedStandardCompare($1.appInfo.displayName()) == .orderedAscending }
        self.localHiddenApps.sort { $0.appInfo.displayName().localizedStandardCompare($1.appInfo.displayName()) == .orderedAscending }
    }
    
    private func cancelChanges() {
        presentationMode.wrappedValue.dismiss()
    }
    
    private func saveChanges() {
        let manager = LCAppSortManager.shared
        
        let newCustomOrder = (localApps + localHiddenApps)
            .compactMap { manager.getUniqueIdentifier(for: $0) }
        
        manager.customSortOrder = newCustomOrder
        manager.appSortType = .custom
        
        presentationMode.wrappedValue.dismiss()
    }
}
