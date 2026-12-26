//
//  LCAppIconColor.swift
//  LiveContainerSwiftUI
//

import Foundation
import SwiftUI
import UIKit

enum LCAppIconColor {
    static func mainColor(for appInfo: LCAppInfo, darkModeIcon: Bool) -> UIColor? {
        if darkModeIcon, let cached = appInfo.cachedColorDark { return cached }
        if !darkModeIcon, let cached = appInfo.cachedColor { return cached }
        guard let icon = appInfo.iconIsDarkIcon(darkModeIcon), let cgImage = icon.cgImage else { return nil }

        var pixelData = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(
            data: &pixelData,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        let average = UIColor(
            red: CGFloat(pixelData[0]) / 255,
            green: CGFloat(pixelData[1]) / 255,
            blue: CGFloat(pixelData[2]) / 255,
            alpha: 1
        )
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)

        let color: UIColor = (brightness < 0.1 && saturation < 0.1)
            ? .systemRed
            : UIColor(hue: hue, saturation: saturation, brightness: max(brightness, 0.3), alpha: 1)
        if darkModeIcon {
            appInfo.cachedColorDark = color
        } else {
            appInfo.cachedColor = color
        }
        return color
    }
}
