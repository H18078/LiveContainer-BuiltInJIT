//
//  LCDivider.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// Hairline between rows of a group; aligned with the row text, not the icon.
struct LCDivider: View {
    var leadingInset: CGFloat = 58
    var body: some View {
        Rectangle()
            .fill(LCTheme.separator)
            .frame(height: 1)
            .padding(.leading, leadingInset)
    }
}
