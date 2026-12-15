import SwiftUI
import AppKit
import CoreText

enum DesignTokens {
    static let pagePadding: CGFloat = 20
    static let sectionSpacing: CGFloat = 12
    static let cardPadding: CGFloat = 12
    static let cardRadius: CGFloat = 6

    private static let registeredFontName: String? = {
        let url = Bundle.main.url(
            forResource: "GeistMono-Variable",
            withExtension: "ttf",
            subdirectory: "Fonts"
        ) ?? Bundle.main.url(
            forResource: "GeistMono-Variable",
            withExtension: "ttf"
        )

        guard let url else {
            return nil
        }

        CTFontManagerRegisterFontsForURL(
            url as CFURL,
            .process,
            nil
        )

        guard let descriptors =
            CTFontManagerCreateFontDescriptorsFromURL(
                url as CFURL
            ) as? [CTFontDescriptor],
            let descriptor = descriptors.first,
            let name = CTFontDescriptorCopyAttribute(
                descriptor,
                kCTFontNameAttribute
            ) as? String,
            NSFont(name: name, size: 13) != nil
        else {
            return nil
        }

        return name
    }()

    static func mono(
        size: CGFloat,
        weight: Font.Weight = .regular
    ) -> Font {
        if let name = registeredFontName {
            return Font.custom(name, size: size)
                .weight(weight)
        }

        return Font.system(
            size: size,
            weight: weight,
            design: .monospaced
        )
    }

    static let titleFont = mono(
        size: 32, weight: .semibold
    )

    static let sectionFont = mono(
        size: 10, weight: .semibold
    )

    static let bodyFont = mono(size: 12)
    static let captionFont = mono(size: 10)

    static let counterFont = mono(
        size: 22, weight: .medium
    )

    static let successColor = Color.green
    static let warningColor = Color(
        red: 0.78, green: 0.49, blue: 0.05
    )
    static let errorColor = Color.red
}
