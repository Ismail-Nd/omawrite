import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The status bar (spec §4), 28 px under a hairline, saying where the note is
// and how it stands, and nothing that happened (that is a toast's job):
//
//   Projects › Roadmap                Ln 4, Col 2 · 3 links · 412 words · 2 min · ●
//
// The crumbs are the note's folders inside the notes folder, the current one
// semibold; a folder crumb reveals that folder. On the right: Ln/Col in Source
// mode, the links into this note, the words (or "38 of 412 words" while text
// is selected), the reading time, and the save dot: faint once saved, accent
// while changes wait, danger with "Not saved · Retry" when a save failed.
Rectangle {
    id: bar
    required property var ui
    property var current: null        // the active document's Backend
    property var pane: null           // the active DocumentPane
    property var library: null
    property var workspace: null
    property string viewMode: "live"
    property bool typewriter: false
    property bool saveFailed: false
    property var goals: null          // the stats popover: goal progress for the ring
    signal folderClicked(string folderPath)
    signal linksClicked()
    signal retrySave()
    signal wordsClicked()

    implicitHeight: ui.statusHeight
    color: ui.page

    Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: bar.ui.hairline }

    // Where the note lives in the notes folder, as path segments without the
    // extension.
    readonly property var crumbs: {
        if (!current) return [];
        const url = current.fileUrl.toString();
        if (url === "") return [current.fileName.replace(/\.(md|markdown)$/i, "")];
        const folder = workspace && workspace.folder.toString() !== "" ? workspace.folder.toString() + "/" : "";
        const inside = folder !== "" && url.indexOf(folder) === 0;
        const relative = decodeURIComponent(inside ? url.slice(folder.length) : url.slice(url.lastIndexOf("/") + 1));
        return relative.replace(/\.(md|markdown)$/i, "").split("/");
    }
    readonly property int wordCount: current ? current.wordCount : 0
    readonly property int minutes: !current ? 0 : current.readingMinutes !== undefined
        ? current.readingMinutes : Math.ceil(wordCount / 200)
    readonly property int selectedWords: pane && pane.selectedWordCount !== undefined ? pane.selectedWordCount : 0
    readonly property int linkCount: library && library.backlinks ? library.backlinks.count : 0
    readonly property bool showPosition: viewMode === "source" && pane && pane.cursorLine !== undefined

    component Separator: Label {
        text: "·"
        color: bar.ui.disabled
        font.family: bar.ui.uiFont
        font.pixelSize: bar.ui.small
        Layout.alignment: Qt.AlignVCenter
    }
    component Item12: Label {
        color: bar.ui.muted
        font.family: bar.ui.uiFont
        font.pixelSize: bar.ui.small
        font.features: bar.ui.tabularNumbers
        textFormat: Text.PlainText
        Layout.alignment: Qt.AlignVCenter
    }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: 1
        anchors.leftMargin: bar.ui.gap12
        anchors.rightMargin: bar.ui.gap12
        spacing: bar.ui.gap8

        // Crumbs. When they don't fit, the leading folders give way first:
        // the row is right-aligned inside a clipped box.
        Item {
            id: crumbBox
            objectName: "statusCrumbs"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            Row {
                id: crumbRow
                anchors.verticalCenter: parent.verticalCenter
                x: Math.min(0, crumbBox.width - width)
                spacing: bar.ui.gap4
                Repeater {
                    model: bar.crumbs
                    delegate: Row {
                        id: crumb
                        required property string modelData
                        required property int index
                        readonly property bool last: index === bar.crumbs.length - 1
                        spacing: bar.ui.gap4
                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            text: crumb.modelData
                            color: crumb.last || crumbMouse.containsMouse ? bar.ui.text : bar.ui.muted
                            font.family: bar.ui.uiFont
                            font.pixelSize: bar.ui.small
                            font.weight: crumb.last ? Font.DemiBold : Font.Normal
                            textFormat: Text.PlainText
                            MouseArea {
                                id: crumbMouse
                                anchors.fill: parent
                                enabled: !crumb.last
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: bar.folderClicked(bar.crumbs.slice(0, crumb.index + 1).join("/"))
                            }
                        }
                        OutlineIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !crumb.last
                            width: bar.ui.smallIconSize; height: width
                            name: Qt.application.layoutDirection === Qt.RightToLeft ? "chevron-left" : "chevron-right"
                            color: bar.ui.disabled
                        }
                    }
                }
            }
        }

        Item12 {
            visible: bar.typewriter
            text: qsTr("Typewriter")
            font.pixelSize: bar.ui.caption
        }
        Separator { visible: bar.typewriter }

        Item12 {
            objectName: "statusPosition"
            visible: bar.showPosition
            text: bar.showPosition ? qsTr("Ln %1, Col %2").arg(bar.pane.cursorLine.toLocaleString(Qt.locale(), 'f', 0))
                                         .arg(bar.pane.cursorColumn.toLocaleString(Qt.locale(), 'f', 0)) : ""
        }
        Separator { visible: bar.showPosition }

        Item12 {
            objectName: "statusLinks"
            visible: bar.library !== null && bar.current && bar.current.fileUrl.toString() !== ""
            text: qsTr("%Ln links", "", bar.linkCount)
            color: linksMouse.containsMouse ? bar.ui.text : bar.ui.muted
            MouseArea {
                id: linksMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.linksClicked()
            }
        }
        Separator { visible: bar.library !== null && bar.current && bar.current.fileUrl.toString() !== "" }

        StatsPopover.GoalRing {
            objectName: "statusGoalRing"
            ui: bar.ui
            visible: !!bar.goals && bar.goals.goalTarget > 0
            Layout.alignment: Qt.AlignVCenter
            progress: bar.goals ? bar.goals.progress : 0
            ToolTip.visible: wordsMouse.containsMouse && visible
            ToolTip.delay: 450
            ToolTip.text: bar.goals ? qsTr("%1 words toward your goal").arg(bar.goals.goalText) : ""
        }
        Item12 {
            objectName: "wordCountLabel"
            color: wordsMouse.containsMouse ? bar.ui.text : bar.ui.muted
            MouseArea {
                id: wordsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.wordsClicked()
            }
            text: bar.selectedWords > 0
                ? qsTr("%1 of %Ln words", "", bar.wordCount).arg(bar.selectedWords.toLocaleString(Qt.locale(), 'f', 0))
                : qsTr("%Ln words", "", bar.wordCount)
        }
        Separator { visible: bar.wordCount > 0 }
        Item12 {
            objectName: "statusMinutes"
            visible: bar.wordCount > 0
            text: qsTr("%Ln min", "", Math.max(1, bar.minutes))
        }
        Separator {}

        // Save state.
        Row {
            objectName: "saveState"
            Layout.alignment: Qt.AlignVCenter
            spacing: bar.ui.gap6
            readonly property string saveStatus: bar.saveFailed ? "error" : bar.current && bar.current.modified ? "dirty" : "saved"
            Rectangle {
                objectName: "saveDot"
                anchors.verticalCenter: parent.verticalCenter
                width: bar.ui.s(6); height: width; radius: width / 2
                color: parent.saveStatus === "error" ? bar.ui.danger : parent.saveStatus === "dirty" ? bar.ui.accent : bar.ui.disabled
                ToolTip.visible: dotMouse.containsMouse
                ToolTip.text: parent.saveStatus === "dirty" ? qsTr("Unsaved changes") : parent.saveStatus === "error" ? qsTr("Not saved") : qsTr("Saved")
                ToolTip.delay: 450
                MouseArea { id: dotMouse; anchors.fill: parent; anchors.margins: -bar.ui.gap6; hoverEnabled: true }
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.saveStatus === "error"
                text: qsTr("Not saved")
                color: bar.ui.danger
                font.family: bar.ui.uiFont
                font.pixelSize: bar.ui.small
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.saveStatus === "error"
                text: "·"
                color: bar.ui.disabled
                font.family: bar.ui.uiFont
                font.pixelSize: bar.ui.small
            }
            Label {
                objectName: "retrySave"
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.saveStatus === "error"
                text: qsTr("Retry")
                color: retryMouse.containsMouse ? bar.ui.text : bar.ui.muted
                font.family: bar.ui.uiFont
                font.pixelSize: bar.ui.small
                font.underline: retryMouse.containsMouse
                MouseArea {
                    id: retryMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.retrySave()
                }
            }
        }
    }
}
