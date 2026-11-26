import SwiftUI

extension FLXTheme {
    /// Ember: charcoal canvas, emerald light, milk secondary.
    /// Light mode is out of scope — both appearance slots hold the charcoal values
    /// so an OS appearance change can never reveal an unstyled light surface.
    public static let ember = FLXTheme(
        colors: FLXColorTokens(
            background: Color(flxLight: Color(red: 0.0706, green: 0.0706, blue: 0.0706), dark: Color(red: 0.0706, green: 0.0706, blue: 0.0706)), // #121212
            foreground: Color(flxLight: Color(red: 0.9255, green: 0.9255, blue: 0.9255), dark: Color(red: 0.9255, green: 0.9255, blue: 0.9255)), // #ECECEC
            card: Color(flxLight: Color(red: 0.1059, green: 0.1059, blue: 0.1059), dark: Color(red: 0.1059, green: 0.1059, blue: 0.1059)), // #1B1B1B
            cardForeground: Color(flxLight: Color(red: 0.9255, green: 0.9255, blue: 0.9255), dark: Color(red: 0.9255, green: 0.9255, blue: 0.9255)), // #ECECEC
            popover: Color(flxLight: Color(red: 0.1373, green: 0.1373, blue: 0.1373), dark: Color(red: 0.1373, green: 0.1373, blue: 0.1373)), // #232323
            popoverForeground: Color(flxLight: Color(red: 0.9255, green: 0.9255, blue: 0.9255), dark: Color(red: 0.9255, green: 0.9255, blue: 0.9255)), // #ECECEC
            primary: Color(flxLight: Color(red: 0.0627, green: 0.7255, blue: 0.5059), dark: Color(red: 0.0627, green: 0.7255, blue: 0.5059)), // #10B981
            primaryForeground: Color(flxLight: Color(red: 0.0000, green: 0.0000, blue: 0.0000), dark: Color(red: 0.0000, green: 0.0000, blue: 0.0000)), // #000000
            secondary: Color(flxLight: Color(red: 0.9490, green: 0.9294, blue: 0.8627), dark: Color(red: 0.9490, green: 0.9294, blue: 0.8627)), // #F2EDDC milk
            secondaryForeground: Color(flxLight: Color(red: 0.0000, green: 0.0000, blue: 0.0000), dark: Color(red: 0.0000, green: 0.0000, blue: 0.0000)), // #000000
            muted: Color(flxLight: Color(red: 0.1216, green: 0.1216, blue: 0.1216), dark: Color(red: 0.1216, green: 0.1216, blue: 0.1216)), // #1F1F1F
            mutedForeground: Color(flxLight: Color(red: 0.6471, green: 0.6471, blue: 0.6275), dark: Color(red: 0.6471, green: 0.6471, blue: 0.6275)), // #A5A5A0
            accent: Color(flxLight: Color(red: 0.0706, green: 0.1608, blue: 0.1216), dark: Color(red: 0.0706, green: 0.1608, blue: 0.1216)), // #12291F
            accentForeground: Color(flxLight: Color(red: 0.0627, green: 0.7255, blue: 0.5059), dark: Color(red: 0.0627, green: 0.7255, blue: 0.5059)), // #10B981
            destructive: Color(flxLight: Color(red: 1.0000, green: 0.4196, blue: 0.3529), dark: Color(red: 1.0000, green: 0.4196, blue: 0.3529)), // #FF6B5A
            destructiveForeground: Color(flxLight: Color(red: 0.0000, green: 0.0000, blue: 0.0000), dark: Color(red: 0.0000, green: 0.0000, blue: 0.0000)), // #000000
            border: Color(flxLight: Color(red: 0.0706, green: 0.0706, blue: 0.0706), dark: Color(red: 0.0706, green: 0.0706, blue: 0.0706)), // #121212 == background: stray strokes are invisible
            input: Color(flxLight: Color(red: 0.1216, green: 0.1216, blue: 0.1216), dark: Color(red: 0.1216, green: 0.1216, blue: 0.1216)), // #1F1F1F
            ring: Color(flxLight: Color(red: 0.0627, green: 0.7255, blue: 0.5059), dark: Color(red: 0.0627, green: 0.7255, blue: 0.5059)), // #10B981
            tint: Color(flxLight: Color(red: 0.0627, green: 0.7255, blue: 0.5059), dark: Color(red: 0.0627, green: 0.7255, blue: 0.5059)) // #10B981
        ),
        radius: FLXRadiusScale(base: 16)
    )
}
