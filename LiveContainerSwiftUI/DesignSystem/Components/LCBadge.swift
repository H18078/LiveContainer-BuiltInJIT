//
//  LCBadge.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI

// MARK: - Badges
/// A small capsule label for metadata on cards (shared, JIT, 32-bit…).
struct LCBadge: View {
    let text: String?
    let systemImage: String?
    var tint: Color

    init(_ text: String, systemImage: String? = nil, tint: Color = LCTheme.accent) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
    }

    init(systemImage: String, tint: Color = LCTheme.accent) {
        self.text = nil
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption.weight(.bold))
            }
            if let text {
                Text(text)
                    .font(.caption.weight(.semibold))
            }
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(tint.opacity(0.14), in: Capsule())
    }
}
