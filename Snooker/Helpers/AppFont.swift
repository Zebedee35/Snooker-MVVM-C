//
//  AppFont.swift
//  Snooker
//
//  Created by Tayfun Susamcioglu on 28.12.2025.
//

import UIKit

// MARK: - App Font

/// Uygulama genelinde kullanılan Geogrotesque font ailesi
enum AppFont {
    
    // MARK: - Font Names
    
    private enum FontName: String {
        case thin = "Geogrotesque-Thin"
        case ultraLight = "Geogrotesque-UltraLight"
        case light = "Geogrotesque-Light"
        case regular = "Geogrotesque-Regular"
        case medium = "Geogrotesque-Medium"
        case semiBold = "Geogrotesque-SemiBold"
        case bold = "Geogrotesque-Bold"
    }
    
    // MARK: - Font Methods
    
    static func thin(size: CGFloat) -> UIFont {
        font(.thin, size: size, weight: .thin)
    }
    
    static func ultraLight(size: CGFloat) -> UIFont {
        font(.ultraLight, size: size, weight: .ultraLight)
    }
    
    static func light(size: CGFloat) -> UIFont {
        font(.light, size: size, weight: .light)
    }
    
    static func regular(size: CGFloat) -> UIFont {
        font(.regular, size: size, weight: .regular)
    }
    
    static func medium(size: CGFloat) -> UIFont {
        font(.medium, size: size, weight: .medium)
    }
    
    static func semiBold(size: CGFloat) -> UIFont {
        font(.semiBold, size: size, weight: .semibold)
    }
    
    static func bold(size: CGFloat) -> UIFont {
        font(.bold, size: size, weight: .bold)
    }

    /// The new interface is set in the system's typeface, also on the screens
    /// it shares with the classic one.
    private static func font(_ name: FontName, size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let classic = InterfaceStyle.usesClassic ? UIFont(name: name.rawValue, size: size) : nil
        return classic ?? .systemFont(ofSize: size, weight: weight)
    }
    
    // MARK: - Debug Helper
    
    /// Tüm yüklü fontları konsola yazdırır (debug için)
    static func printAllFonts() {
        for family in UIFont.familyNames.sorted() {
            print("Family: \(family)")
            for name in UIFont.fontNames(forFamilyName: family) {
                print("  - \(name)")
            }
        }
    }
}
