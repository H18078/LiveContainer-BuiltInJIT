//
//  LCAppSkeletonBanner.swift
//  LiveContainerSwiftUI
//
//  The placeholder card for an app that is hidden behind Face ID: same shape
//  as LCAppBanner in list layout, animated by the SwiftPieces SkeletonLoader.
//

import SwiftUI

struct LCAppSkeletonBanner: View {
    var body: some View {
        HStack(spacing: LCTheme.s3) {
            RoundedRectangle(cornerRadius: 56 * 0.225, style: .continuous)
                .fill(LCTheme.fill)
                .frame(width: 56, height: 56)
            VStack(alignment: .leading, spacing: 7) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(LCTheme.fill)
                    .frame(width: 128, height: 15)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LCTheme.fill)
                    .frame(width: 176, height: 11)
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(LCTheme.fill)
                    .frame(width: 96, height: 10)
            }
            Spacer(minLength: 0)
            Capsule()
                .fill(LCTheme.fill)
                .frame(width: 76, height: 38)
        }
        .padding(14)
        .lcCardSurface()
        .skeleton(isLoading: true)
        .accessibilityLabel("lc.common.loading".loc)
    }
}
