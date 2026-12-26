//
//  LCRowGroup.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// A card holding rows, separated by hairlines that start at the text edge.
struct LCRowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .lcCardSurface()
        .clipShape(RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: LCTheme.cardRadius, style: .continuous)
                .stroke(LCTheme.separator.opacity(0.6), lineWidth: 0.5)
        )
    }
}
