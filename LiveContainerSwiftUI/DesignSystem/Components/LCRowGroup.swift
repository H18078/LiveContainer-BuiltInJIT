//
//  LCRowGroup.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// A SwiftPieces glass card holding rows, separated by hairlines that start at
/// the text edge.
struct LCRowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .lcCardSurface()
    }
}
