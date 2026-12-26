//
//  LCCard.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Card
/// A surface panel: the one container screens group content in.
struct LCCard<Content: View>: View {
    var padding: CGFloat = LCTheme.cardPadding
    var radius: CGFloat = LCTheme.cardRadius
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lcCardSurface(radius: radius)
    }
}
