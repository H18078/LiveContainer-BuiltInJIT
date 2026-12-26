//
//  LCShareFile.swift
//  LiveContainerSwiftUI
//

import Foundation

/// A file handed to the share sheet (the wrapped app icon).
struct LCShareFile: Identifiable {
    let id = UUID()
    let url: URL
}
