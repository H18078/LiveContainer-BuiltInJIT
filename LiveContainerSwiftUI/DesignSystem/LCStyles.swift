//
//  LCStyles.swift
//  LiveContainerSwiftUI
//
//  The SwiftPieces components whose primary action is LiveContainer's accent:
//  a red glass pill with white label instead of the grey ink-glass tint.
//

import SwiftUI

extension ElasticButton.Style {
    /// The primary action: the SwiftPieces red, white label, pill corners.
    static let lcAccent = ElasticButton.Style(
        fill: LCTheme.accent,
        ink: LCTheme.onAccent,
        radius: 26,
        height: 52,
        padding: 20,
        depth: false
    )
}

extension OutcomeScreen.Style {
    /// Result / empty screen: the primary button is the red accent with white
    /// text, and the empty mark sits on no disc (no grey background behind it).
    static let lc = OutcomeScreen.Style(
        empty: .clear,
        signal: LCTheme.accent,
        signalInk: LCTheme.onAccent
    )
}
