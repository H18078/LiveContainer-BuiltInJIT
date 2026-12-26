//
//  LCYesNoText.swift
//  LiveContainerSwiftUI
//
//  Part of the design system (see LCTheme.swift).
//

import SwiftUI


/// A yes/no value on a row: green for yes, red for no.
struct LCYesNoText: View {
    let value: Bool
    init(_ value: Bool) { self.value = value }
    var body: some View {
        Text(value ? "lc.common.yes".loc : "lc.common.no".loc)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(value ? LCTheme.success : LCTheme.destructive)
    }
}
