//
//  LCTheme.swift
//  LiveContainerSwiftUI
//
//  The app's design tokens, in one place: one accent, one cool grey family,
//  one radius scale, one spacing rhythm, one shadow. Every screen takes its
//  colours and metrics from here (and from the SwiftPieces components in
//  SwiftPieces/), never from a literal.
//

import SwiftUI

enum LCTheme {

    // MARK: Colour — one accent, locked

    /// Cobalt: the one accent. Primary actions, active states, progress.
    static let accent = Color(light: 0x2E63F6, dark: 0x6E97FF)
    /// Ink that sits on `accent`.
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x06102B)
    /// Soft accent wash behind icons and selected chips.
    static let accentWash = Color(light: 0xE6EDFF, dark: 0x1B2747)
    static let destructive = Color(light: 0xE5483A, dark: 0xFF7365)
    static let success = Color(light: 0x188A44, dark: 0x3CCF6A)
    static let warning = Color(light: 0xB96A00, dark: 0xFFB548)

    // MARK: Neutrals — one cool grey family, both themes

    /// The page behind the cards.
    static let background = Color(light: 0xF2F4F8, dark: 0x0B0C0F)
    /// Cards and sheets.
    static let surface = Color(light: 0xFFFFFF, dark: 0x181A20)
    /// Chips, icon tiles, fields inside a card.
    static let fill = Color(light: 0xEDF0F5, dark: 0x242830)
    /// Hairline between rows.
    static let separator = Color(light: 0xE1E5EC, dark: 0x2B3038)
    static let label = Color(light: 0x0E1116, dark: 0xF5F7FA)
    static let secondaryLabel = Color(light: 0x5B6472, dark: 0x9AA4B5)
    static let tertiaryLabel = Color(light: 0x8892A2, dark: 0x667084)

    // MARK: Shape — one radius scale

    /// Cards, sheets: 26 pt, continuous.
    static let cardRadius: CGFloat = 26
    /// Controls, tiles, badges that are not capsules: 16 pt.
    static let controlRadius: CGFloat = 16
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
    static let dockClearance: CGFloat = 96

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

    /// The surface a card or a sheet panel uses: continuous corners and one
    /// soft lift (never a border and a shadow and a fill all at once).
    func lcCardSurface(radius: CGFloat = LCTheme.cardRadius) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LCTheme.surface)
                .shadow(color: Color.black.opacity(0.06), radius: 16, x: 0, y: 8)
        )
    }

    /// A glass chip: SwiftPieces' liquid glass where it runs (iOS 26), a
    /// material below. For controls that float over content.
    func lcGlassChip(_ shape: GlassSurface.SurfaceShape = .capsule, tint: Color? = nil, interactive: Bool = true) -> some View {
        glassSurface(shape, tint: tint, interactive: interactive)
    }
}
