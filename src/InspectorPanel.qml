import QtCore
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The right-hand inspector: the note's outline, the notes that link to it, and
// what it is (words, characters, reading time, where it lives). It follows the
// active tab.
Rectangle {
    id: inspector
    required property var ui
    required property var current
    required property var library
    property var pane: null
    signal openUrl(url url)
    signal close()

    color: ui.panel
    property bool outlineOpen: true
    property bool backlinksOpen: true
    property bool infoOpen: true

    // The backend's outline when it has one, otherwise the headings scanned
    // here from the editor's text, refreshed when typing pauses.
    readonly property bool backendOutline: current !== null && current.outline !== undefined
    property var scannedOutline: []
    readonly property var outline: backendOutline ? current.outline : scannedOutline

    function rescan() {
        if (backendOutline || !pane) { scannedOutline = []; return; }
        scannedOutline = pane.headings();
    }
    Timer { id: rescanDelay; interval: 400; onTriggered: inspector.rescan() }
    onPaneChanged: rescan()
    onVisibleChanged: if (visible) rescan()
    Connections {
        target: inspector.current
        ignoreUnknownSignals: true
        function onWordCountChanged() { if (inspector.visible) rescanDelay.restart(); }
    }

    // Where the note lives, said as briefly as is still unambiguous: inside
    // the notes folder relative to it, elsewhere with the home folder as ~.
    function location(url) {
        if (url.toString() === "") return qsTr("Not saved yet");
        let path = decodeURIComponent(url.toString().replace(/^file:\/\//, ""));
        const folder = inspector.folderPath;
        if (folder !== "" && path.indexOf(folder + "/") === 0) return path.slice(folder.length + 1);
        const home = StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace(/^file:\/\//, "");
        if (home !== "" && path.indexOf(home + "/") === 0) return "~" + path.slice(home.length);
        return path;
    }
    property string folderPath: ""
    function formatCount(n) { return Number(n).toLocaleString(Qt.locale(), 'f', 0); }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: ui.barHeight
            Layout.leftMargin: ui.s(16)
            Layout.rightMargin: ui.s(6)
            Label {
                horizontalAlignment: Text.AlignLeft
                Layout.fillWidth: true
                text: inspector.current ? inspector.current.fileName.replace(/\.(md|markdown)$/i, "") : ""
                color: ui.text
                font.family: ui.uiFont; font.pixelSize: ui.title; font.weight: Font.DemiBold
                elide: Text.ElideRight; textFormat: Text.PlainText
            }
            OutlineIconButton {
                iconName: "close"; iconColor: ui.text; radius: ui.radiusSmall
                implicitWidth: ui.iconButton; implicitHeight: ui.iconButton; iconSize: ui.iconSize
                tooltip: qsTr("Hide inspector · Ctrl+Shift+I")
                onClicked: inspector.close()
            }
        }

        Flickable {
            id: scroller
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: body.implicitHeight + ui.s(16)
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: body
                width: scroller.width

                SectionHeading {
                    ui: inspector.ui
                    text: qsTr("Outline")
                    open: inspector.outlineOpen
                    onToggled: inspector.outlineOpen = !inspector.outlineOpen
                }
                Repeater {
                    model: inspector.outlineOpen ? inspector.outline : []
                    delegate: SidebarRow {
                        required property var modelData
                        ui: inspector.ui
                        width: body.width
                        height: ui.s(26)
                        // Levels below the first indent; the chevron column
                        // stays empty so titles line up with the headings.
                        depth: Math.max(0, Math.min(4, modelData.level - 1))
                        disclosureColumn: false
                        leadingInset: ui.s(16)
                        label: modelData.title
                        emphasized: modelData.level <= 1
                        onClicked: if (inspector.pane) inspector.pane.jumpTo(modelData.position)
                    }
                }
                Label {
                    horizontalAlignment: Text.AlignLeft
                    visible: inspector.outlineOpen && inspector.outline.length === 0
                    width: body.width
                    leftPadding: ui.s(16); rightPadding: ui.s(16); bottomPadding: ui.s(6)
                    text: qsTr("Headings you write appear here.")
                    color: ui.muted
                    font.family: ui.uiFont; font.pixelSize: ui.small
                    wrapMode: Text.Wrap
                }

                SectionHeading {
                    ui: inspector.ui
                    visible: inspector.library !== null
                    text: backlinkRepeater.count > 0 ? qsTr("Backlinks · %1").arg(backlinkRepeater.count) : qsTr("Backlinks")
                    open: inspector.backlinksOpen
                    onToggled: inspector.backlinksOpen = !inspector.backlinksOpen
                }
                Repeater {
                    id: backlinkRepeater
                    model: inspector.library ? inspector.library.backlinks : null
                    delegate: Item {
                        id: link
                        required property var model
                        width: body.width
                        visible: inspector.backlinksOpen
                        height: visible ? ui.tallRowHeight + ui.s(4) : 0
                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: ui.s(6); anchors.rightMargin: ui.s(6)
                            anchors.topMargin: 1; anchors.bottomMargin: 1
                            radius: ui.radiusSmall
                            color: linkMouse.containsMouse ? ui.hover : "transparent"
                        }
                        Column {
                            anchors.left: parent.left; anchors.right: parent.right
                            anchors.leftMargin: ui.s(16); anchors.rightMargin: ui.s(14)
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: ui.s(2)
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                width: parent.width
                                text: link.model.title
                                color: ui.text
                                font.family: ui.uiFont; font.pixelSize: ui.body; font.weight: Font.Medium
                                elide: Text.ElideRight; textFormat: Text.PlainText
                            }
                            Label {
                                horizontalAlignment: Text.AlignLeft
                                width: parent.width
                                text: link.model.snippet
                                color: ui.muted
                                font.family: ui.uiFont; font.pixelSize: ui.caption
                                elide: Text.ElideRight; textFormat: Text.PlainText
                            }
                        }
                        MouseArea {
                            id: linkMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: inspector.openUrl(link.model.url)
                        }
                    }
                }
                Label {
                    horizontalAlignment: Text.AlignLeft
                    visible: inspector.library !== null && inspector.backlinksOpen && backlinkRepeater.count === 0
                    width: body.width
                    leftPadding: ui.s(16); rightPadding: ui.s(16); bottomPadding: ui.s(6)
                    text: qsTr("No notes link here yet. Link with [[%1]].").arg(inspector.current ? inspector.current.fileName.replace(/\.(md|markdown)$/i, "") : "")
                    color: ui.muted
                    font.family: ui.uiFont; font.pixelSize: ui.small
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                }

                SectionHeading {
                    ui: inspector.ui
                    text: qsTr("Info")
                    open: inspector.infoOpen
                    onToggled: inspector.infoOpen = !inspector.infoOpen
                }
                Repeater {
                    model: inspector.infoOpen && inspector.current ? [
                        { label: qsTr("Words"), value: inspector.formatCount(inspector.current.wordCount) },
                        { label: qsTr("Characters"), value: inspector.current.characterCount !== undefined ? inspector.formatCount(inspector.current.characterCount) : "" },
                        { label: qsTr("Reading"), value: inspector.current.readingMinutes !== undefined ? qsTr("%Ln min", "", inspector.current.readingMinutes) : qsTr("%Ln min", "", Math.max(1, Math.ceil(inspector.current.wordCount / 200))) },
                        { label: qsTr("Saved"), value: inspector.current.modified ? qsTr("Unsaved changes") : qsTr("Up to date") },
                        { label: qsTr("Location"), value: inspector.location(inspector.current.fileUrl) }
                    ].filter(function(row) { return row.value !== ""; }) : []
                    delegate: RowLayout {
                        required property var modelData
                        width: body.width
                        spacing: ui.s(8)
                        Label {
                            Layout.leftMargin: ui.s(16)
                            Layout.preferredWidth: ui.s(84)
                            Layout.alignment: Qt.AlignTop
                            topPadding: ui.s(4); bottomPadding: ui.s(4)
                            text: modelData.label
                            color: ui.muted
                            font.family: ui.uiFont; font.pixelSize: ui.small
                        }
                        Label {
                            horizontalAlignment: Text.AlignLeft
                            Layout.fillWidth: true
                            Layout.rightMargin: ui.s(16)
                            topPadding: ui.s(4); bottomPadding: ui.s(4)
                            text: modelData.value
                            color: ui.text
                            font.family: ui.uiFont; font.pixelSize: ui.small
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideMiddle
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }
}
