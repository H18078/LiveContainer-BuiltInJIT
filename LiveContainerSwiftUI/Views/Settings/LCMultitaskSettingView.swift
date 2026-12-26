//
//  LCMultitaskSettingView.swift
//  LiveContainer
//
//  Created by s s on 2026/3/21.
//

import SwiftUI

struct LCMultitaskSettingView: View {
    @AppStorage("LCMultitaskMode", store: LCUtils.appGroupUserDefault) var multitaskMode: MultitaskMode = .virtualWindow
    @AppStorage("LCLaunchInMultitaskMode") var launchInMultitaskMode = false
    @AppStorage("LCLaunchMultitaskMaximized") var launchMultitaskMaximized = false
    @AppStorage("LCMultitaskBottomWindowBar", store: LCUtils.appGroupUserDefault) var bottomWindowBar = false
    @AppStorage("LCAutoEndPiP", store: LCUtils.appGroupUserDefault) var autoEndPiP = false
    @AppStorage("LCSkipTerminatedScreen", store: LCUtils.appGroupUserDefault) var skipTerminatedScreen = false
    @AppStorage("LCRestartTerminatedApp", store: LCUtils.appGroupUserDefault) var restartTerminatedApp = false
    @AppStorage("LCMaxOneAppOnStage", store: LCUtils.appGroupUserDefault) var onlyOneAppOnStage = false
    @AppStorage("LCDockWidth", store: LCUtils.appGroupUserDefault) var dockWidth: Double = 80
    @AppStorage("LCHideCollapsedDock", store: LCUtils.appGroupUserDefault) var hideCollapsedDock: Bool = false
    @AppStorage("LCRedirectURLToHost", store: LCUtils.appGroupUserDefault) var redirectURLToHost = false
    
    var body: some View {
        LCPage(spacing: LCTheme.s6) {
            if UIApplication.shared.supportsMultipleScenes {
                LCSection {
                    ChoiceGroup(
                        "lc.settings.multitaskMode".loc,
                        options: [MultitaskMode.virtualWindow, .nativeWindow],
                        selection: $multitaskMode,
                        label: { mode in
                            mode == .virtualWindow
                                ? "lc.settings.multitaskMode.virtualWindow".loc
                                : "lc.settings.multitaskMode.nativeWindow".loc
                        }
                    )
                }
            }

            LCSection {
                LCRowGroup {
                    LiquidSwitch("lc.settings.autoLaunchInMultitaskMode".loc, isOn: $launchInMultitaskMode)
                        .padding(.horizontal, LCTheme.cardPadding)
                        .padding(.vertical, 6)
                    if multitaskMode == .virtualWindow {
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.settings.launchMultitaskMaximized".loc, isOn: $launchMultitaskMaximized)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                        if launchMultitaskMaximized {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("lc.settings.onlyOneAppOnStage".loc, isOn: $onlyOneAppOnStage)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.settings.autoEndPiP".loc, isOn: $autoEndPiP)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.settings.skipTerminatedScreen".loc, isOn: $skipTerminatedScreen)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                        if skipTerminatedScreen {
                            LCDivider(leadingInset: LCTheme.cardPadding)
                            LiquidSwitch("lc.settings.restartTerminatedApp".loc, isOn: $restartTerminatedApp)
                                .padding(.horizontal, LCTheme.cardPadding)
                                .padding(.vertical, 6)
                        }
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.settings.bottomWindowBar".loc, isOn: $bottomWindowBar)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                        LCDivider(leadingInset: LCTheme.cardPadding)
                        LiquidSwitch("lc.settings.redirectURLToHost".loc, isOn: $redirectURLToHost)
                            .padding(.horizontal, LCTheme.cardPadding)
                            .padding(.vertical, 6)
                    }
                }
            }

            LCSection {
                LCCard {
                    VStack(alignment: .leading, spacing: LCTheme.s4) {
                        HStack {
                            Text("lc.settings.dockWidth".loc)
                                .font(LCFont.rowTitle)
                                .foregroundStyle(LCTheme.label)
                            Spacer()
                            Text("\(Int(dockWidth))px")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(LCTheme.secondaryLabel)
                        }
                        Slider(value: $dockWidth, in: 20...120) {
                            Text("lc.settings.dockWidth".loc)
                        }
                        .tint(LCTheme.accent)
                        LiquidSwitch("lc.settings.hideCollapsedDock".loc, isOn: $hideCollapsedDock)
                    }
                }
            }
        }
        .navigationTitle("lc.appBanner.multitask".loc)
        .navigationBarTitleDisplayMode(.inline)
    }
}
