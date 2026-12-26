//
//  LCNavLink.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Navigation row
/// A row that pushes a destination in the enclosing NavigationStack.
struct LCNavLink<Destination: View>: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var iconTint: Color = LCTheme.accent
    var value: String? = nil
    @ViewBuilder var destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination()
        } label: {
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
