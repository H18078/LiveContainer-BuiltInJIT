//
//  LCPage.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// The scrolling column every page is built on: the page background, one
/// margin, the spacing rhythm between sections, room for the dock.
struct LCPage<Content: View>: View {
    var spacing: CGFloat = LCTheme.s6
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LCColumn(spacing: spacing) {
                content
            }
        }
        .lcPageBackground()
    }
}
