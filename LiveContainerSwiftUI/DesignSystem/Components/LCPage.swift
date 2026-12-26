//
//  LCPage.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Page scaffold
/// The common shape of a page: a scrolling column on the page background,
/// one margin, the spacing rhythm between sections, room for the dock.
struct LCPage<Content: View>: View {
    var spacing: CGFloat = LCTheme.s6
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content
            }
            .padding(.horizontal, LCTheme.pagePadding)
            .padding(.top, LCTheme.s2)
            .padding(.bottom, LCTheme.dockClearance)
        }
        .lcPageBackground()
    }
}
