//
//  LCNavRow.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

/// A row that pushes somewhere: the whole row is a button.
struct LCNavRow: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var iconTint: Color = LCTheme.accent
    var value: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LCRow(title: title, subtitle: subtitle, systemImage: systemImage, iconTint: iconTint, showsChevron: true) {
                if let value {
                    Text(value)
                        .font(.subheadline)
                        .lineLimit(1)
                }
            }
        }
        .buttonStyle(.plain)
    }
}
