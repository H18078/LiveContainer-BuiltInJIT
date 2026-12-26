//
//  LCRow.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// One row inside an LCRowGroup: icon tile, title (+ optional subtitle),
/// whatever the trailing closure shows, optional chevron.
struct LCRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var iconTint: Color = LCTheme.accent
    var showsChevron: Bool = false
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: LCTheme.s3) {
            if let systemImage {
                LCIconTile(systemImage: systemImage, tint: iconTint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(LCFont.rowTitle)
                    .foregroundStyle(LCTheme.label)
                    .fixedSize(horizontal: false, vertical: true)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(LCFont.caption)
                        .foregroundStyle(LCTheme.secondaryLabel)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: LCTheme.s2)
            trailing()
                .foregroundStyle(LCTheme.secondaryLabel)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LCTheme.tertiaryLabel)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, LCTheme.cardPadding)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

extension LCRow where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, systemImage: String? = nil, iconTint: Color = LCTheme.accent, showsChevron: Bool = false) {
        self.init(title: title, subtitle: subtitle, systemImage: systemImage, iconTint: iconTint, showsChevron: showsChevron) { EmptyView() }
    }
}
