//
//  LCTheme.swift
//  LiveContainerSwiftUI
//
//  The app's design tokens, in one place. It follows the SwiftPieces house
//  style: the pale ground #F5F5F5 (dark #121212) with white cards (#1C1C1C in
//  dark) on it, ink text, the SwiftPieces red as the one accent, quiet greys
//  and the pieces' radii. Glass belongs to the controls and navigation that
//  float above the content (dock, buttons, pills, sheets); the content itself
//  stays opaque on the ground, as the SwiftPieces Liquid Glass guide asks.
//

import SwiftUI

enum LCTheme {

    // MARK: Colour — SwiftPieces house palette

    /// The SwiftPieces red: the one accent (checks, selection, progress, primary action).
    static let accent = Color(light: 0xFF0000, dark: 0xFF0000)
    /// Ink that sits on `accent`.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0xFFFFFF)
    /// Ink: the primary action fill (SwiftPieces' ink glass / signal block).
    static let ink = Color(light: 0x0A0A0A, dark: 0xFAFAFA)
    /// Text that sits on `ink`.
    static let onInk = Color(light: 0xFAFAFA, dark: 0x0A0A0A)
    /// Soft accent wash behind icons and selected chips.
    static let accentWash = Color(light: 0xFFE8E6, dark: 0x3A1613)
    static let destructive = Color(light: 0xD12F22, dark: 0xE5483A)
    static let success = Color(light: 0x1F8F45, dark: 0x3CCF6A)
    static let warning = Color(light: 0xB45309, dark: 0xFFB548)

    // MARK: Neutrals — warm-leaning house greys, both themes

    /// The page behind the cards.
    static let background = Color(light: 0xF5F5F5, dark: 0x121212)
    /// Cards and sheets.
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C1C1C)
    /// Chips, icon tiles, fields inside a card.
    static let fill = Color(light: 0xEEEEEE, dark: 0x262626)
    /// Hairline between rows.
    static let separator = Color(light: 0xE4E4E4, dark: 0x2E2E2E)
    static let label = Color(light: 0x0A0A0A, dark: 0xFAFAFA)
    static let secondaryLabel = Color(light: 0x404040, dark: 0xB8B8B8)
    static let tertiaryLabel = Color(light: 0x767674, dark: 0x8C8C8C)

    // MARK: Shape — one radius scale (the pieces' own)

    /// Cards, sheets: 26 pt, continuous.
    static let cardRadius: CGFloat = 26
    /// Controls, tiles, badges that are not capsules: 18 pt.
    static let controlRadius: CGFloat = 18
    /// Small things (icon tiles): 10 pt.
    static let tileRadius: CGFloat = 10

    // MARK: Spacing — 4 pt rhythm

    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
    static let pagePadding: CGFloat = 20
    static let cardPadding: CGFloat = 16
    /// Space a scroll view leaves under its content for the floating dock.
    static let dockClearance: CGFloat = 128

    // MARK: Motion

    static let press = Animation.spring(duration: 0.2, bounce: 0.2)
    static let settle = Animation.spring(duration: 0.4, bounce: 0)
}

// MARK: - Typography (semantic styles only, so Dynamic Type holds)

enum LCFont {
    static let pageTitle = Font.system(.largeTitle, design: .rounded, weight: .bold)
    static let cardTitle = Font.system(.headline, weight: .semibold)
    static let rowTitle = Font.system(.body, weight: .medium)
    static let caption = Font.system(.footnote)
    static let captionStrong = Font.system(.footnote, weight: .semibold)
    static let metric = Font.system(.title, design: .rounded, weight: .bold)
    static let metricLabel = Font.system(.caption, weight: .semibold)
}

// MARK: - Dynamic colour helper

extension Color {
    /// A colour that resolves per appearance from two 0xRRGGBB values.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

// MARK: - Shared view modifiers

extension View {
    /// The page background every screen sits on (behind the cards).
    func lcPageBackground() -> some View {
        background(LCTheme.background.ignoresSafeArea())
    }

    /// A content card: opaque on the theme's surface colour, a hairline and
    /// one soft lift, with the house 26 pt continuous corners. Glass is kept
    /// for the controls that float above content.
    func lcCardSurface(radius: CGFloat = LCTheme.cardRadius) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LCTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .stroke(LCTheme.separator, lineWidth: 0.5)
                )
                .shadow(color: Color.black.opacity(0.05), radius: 12, x: 0, y: 5)
        )
    }

    /// A glass chip: SwiftPieces' liquid glass where it runs (iOS 26), a
    /// material below. For controls that float over content.
    func lcGlassChip(_ shape: GlassSurface.SurfaceShape = .capsule, tint: Color? = nil, interactive: Bool = true) -> some View {
        glassSurface(shape, tint: tint, interactive: interactive)
    }
}
