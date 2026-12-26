//
//  LCTheme+SwiftPieces.swift
//  LiveContainerSwiftUI
//
//  The SwiftPieces components used across the app, dressed in LiveContainer's
//  palette (LCTheme): one accent, one grey family, the same corner radii.
//

import SwiftUI

extension SelectMenuStyle {
    /// The sort / option pill in LiveContainer's colours.
    static let lc = SelectMenuStyle(
        accent: LCTheme.accent,
        onAccent: LCTheme.onAccent,
        label: LCTheme.label,
        secondaryLabel: LCTheme.secondaryLabel,
        divider: LCTheme.separator,
        check: LCTheme.accent
    )
}

extension ViewToggleStyle {
    /// The list/grid lens: accent behind the chosen layout, grey for the other.
    static let lc = ViewToggleStyle(
        accent: LCTheme.accent,
        onAccent: LCTheme.onAccent,
        label: LCTheme.secondaryLabel
    )
}

extension GlassSegmentsStyle {
    /// A quiet track with the chosen segment on a raised surface.
    static let lc = GlassSegmentsStyle(
        track: LCTheme.fill,
        ink: LCTheme.secondaryLabel,
        selectedInk: LCTheme.label,
        indicatorSurface: LCTheme.surface
    )
}

extension LiquidSwitchStyle {
    /// The settings switch: accent track when on, white thumb.
    static let lc = LiquidSwitchStyle(
        onTint: LCTheme.accent,
        thumb: Color(light: 0xFFFFFF, dark: 0xF5F7FA),
        onThumb: Color(light: 0xFFFFFF, dark: 0xFFFFFF),
        symbol: LCTheme.label,
        label: LCTheme.label
    )
}

extension OutcomeScreen.Style {
    /// Result / empty screens: our success and destructive, accent as the signal.
    static let lc = OutcomeScreen.Style(
        success: LCTheme.success,
        failure: LCTheme.destructive,
        empty: LCTheme.secondaryLabel,
        signal: LCTheme.accent,
        signalInk: LCTheme.onAccent,
        text: LCTheme.label,
        muted: LCTheme.secondaryLabel,
        highlight: LCTheme.accent
    )
}

extension ElasticButton.Style {
    /// The primary action button: accent block, capsule-ish corners, no depth.
    static let lcPrimary = ElasticButton.Style(
        fill: LCTheme.accent,
        ink: LCTheme.onAccent,
        radius: 26,
        height: 52,
        padding: 20,
        depth: false
    )
    /// A secondary action: quiet fill on the card.
    static let lcSecondary = ElasticButton.Style(
        fill: LCTheme.fill,
        ink: LCTheme.label,
        radius: 26,
        height: 52,
        padding: 20,
        depth: false
    )
}

extension ExpandableText.Style {
    /// The "more / less" pill in the accent, fading the last line.
    static let lc = ExpandableText.Style(link: LCTheme.accent, linkWeight: .semibold)
}

extension ConfirmSheet.Style {
    /// LiveContainer's colours for the SwiftPieces confirmation card.
    static let lc = ConfirmSheet.Style(
        surface: LCTheme.surface,
        label: LCTheme.label,
        secondaryLabel: LCTheme.secondaryLabel,
        destructive: LCTheme.destructive,
        success: LCTheme.success,
        cornerRadius: LCTheme.cardRadius
    )
}
