//
//  LCSection.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Section
/// A titled block of a page: optional caption, the content, optional footer.
struct LCSection<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: LCTheme.s2 + 2) {
            if let title {
                Text(title.uppercased())
                    .font(LCFont.captionStrong)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .padding(.horizontal, 6)
            }
            content
            if let footer {
                Text(footer)
                    .font(LCFont.caption)
                    .foregroundStyle(LCTheme.secondaryLabel)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
