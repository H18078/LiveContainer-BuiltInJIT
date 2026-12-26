//
//  LCColumn.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// The column inside a page: the same rhythm as LCPage, without a scroll view
/// of its own (for pages whose scroll comes from SwiftPieces, e.g. PullToSearch).
struct LCColumn<Content: View>: View {
    var spacing: CGFloat = LCTheme.s6
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, LCTheme.pagePadding)
        .padding(.top, LCTheme.s2)
        .padding(.bottom, LCTheme.dockClearance)
    }
}
