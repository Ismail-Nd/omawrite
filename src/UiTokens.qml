import QtQuick

// The one place the interface's look is decided, after Monodrive's design
// language: ink is the theme's foreground at a fixed alpha (nothing else makes
// a grey), the accent marks focus and the selection only, and every size is
// written at text scale 1 and scaled here, so the chrome grows with the
// desktop's text size along with the writing.
QtObject {
    id: tokens

    property color background: "#101010"
    property color foreground: "#eeeeee"
    property color accent: "#5584aa"
    // Ink on the accent: dark on a light accent, white on a dark one, since
    // a fixed white label is unreadable on a light accent.
    readonly property color accentForeground: (0.299 * accent.r + 0.587 * accent.g + 0.114 * accent.b) > 0.6 ? "#111111" : "#ffffff"
    property color danger: "#e06c75"
    property bool dark: true
    property real textScale: 1
    // Hyprland's window rounding; 0 on Omarchy's default, so corners stay
    // square unless the desktop rounds its windows.
    property int windowRadius: 0

    function ink(alpha) {
        return Qt.rgba(foreground.r, foreground.g, foreground.b, alpha);
    }
    function s(pixels) {
        return Math.max(1, Math.round(pixels * textScale));
    }

    // Ink alphas from the design language.
    readonly property color text: foreground
    readonly property color muted: ink(0.65)
    readonly property color icon: ink(0.55)
    readonly property color disabled: ink(0.3)
    readonly property color pressed: ink(0.2)
    readonly property color selected: ink(0.14)
    readonly property color outline: ink(0.12)
    readonly property color hover: ink(0.08)
    readonly property color hairline: ink(0.08)
    readonly property color stripe: ink(0.03)

    // Surfaces: the sidebar and inspector sit a shade off the page, and
    // floating surfaces a shade further, so they read without shadows.
    readonly property color page: background
    readonly property color panel: Qt.tint(background, Qt.rgba(foreground.r, foreground.g, foreground.b, dark ? 0.025 : 0.035))
    readonly property color floating: Qt.tint(background, Qt.rgba(foreground.r, foreground.g, foreground.b, dark ? 0.06 : 0.0))
    readonly property color scrim: Qt.rgba(0, 0, 0, dark ? 0.5 : 0.12)

    // Corners follow the windows: rows and buttons never round past 4 px.
    readonly property int radiusSmall: Math.min(4, windowRadius)
    readonly property int radiusCard: Math.min(4, windowRadius)
    readonly property int radiusThumb: Math.min(2, windowRadius)

    // Type, at 11 / 12 / 13 / 14 like Monodrive's caption, small, body, title.
    readonly property string uiFont: "IBM Plex Mono"
    readonly property int caption: s(11)
    readonly property int small: s(12)
    readonly property int body: s(13)
    readonly property int title: s(14)

    // Sizes.
    readonly property int rowHeight: s(28)
    readonly property int tallRowHeight: s(40)
    readonly property int barHeight: s(36)
    readonly property int statusHeight: s(26)
    readonly property int iconButton: s(26)
    readonly property int iconSize: s(14)
    readonly property int fieldHeight: s(28)
    readonly property int sidebarWidth: s(248)
    readonly property int inspectorWidth: s(260)
    readonly property int inset: s(12)
}
