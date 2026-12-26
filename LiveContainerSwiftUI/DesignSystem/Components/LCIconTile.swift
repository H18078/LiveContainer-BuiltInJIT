//
//  LCIconTile.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Rows
/// An SF Symbol on a tinted tile: the leading mark of a row or a header.
struct LCIconTile: View {
    let systemImage: String
    var tint: Color = LCTheme.accent
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: systemImage)
            .font(.subheadline.weight(.semibold))
            .imageScale(.medium)
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.31, style: .continuous))
            .accessibilityHidden(true)
    }
}
