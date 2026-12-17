import QtQuick
import QtQuick.Window

Item {
    id: icon
    property string name
    property color color: "#909191"
    implicitWidth: 16
    implicitHeight: 16
    Canvas {
        id: canvas
        readonly property real dpr: Screen.devicePixelRatio
        width: icon.width * dpr
        height: icon.height * dpr
        transformOrigin: Item.TopLeft
        scale: 1 / dpr
        onDprChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.setTransform(width / 16, 0, 0, height / 16, 0, 0);
            c.clearRect(0, 0, 16, 16);
            c.strokeStyle = icon.color;
            c.fillStyle = icon.color;
            c.lineWidth = 1.4;
            c.lineCap = "round";
            c.lineJoin = "round";
            function line(x,y,a,b) { c.moveTo(x,y); c.lineTo(a,b); }
            function folder() {
                c.moveTo(2,13); c.lineTo(2,3.5); c.lineTo(6,3.5);
                c.lineTo(8,5.5); c.lineTo(14,5.5); c.lineTo(14,13); c.closePath();
            }
            c.beginPath();
            switch (icon.name) {
            case "plus": line(8,3,8,13); line(3,8,13,8); break;
            case "close": line(4,4,12,12); line(12,4,4,12); break;
            case "sidebar": c.rect(2,2.5,12,11); line(6,2.5,6,13.5); break;
            case "folder": folder(); break;
            case "folder-plus":
                folder(); c.stroke(); c.beginPath();
                line(10,7.5,10,11.5); line(8,9.5,12,9.5); break;
            case "file":
                c.moveTo(3.5,2); c.lineTo(9,2); c.lineTo(12.5,5.5); c.lineTo(12.5,14);
                c.lineTo(3.5,14); c.closePath(); line(9,2,9,5.5); line(9,5.5,12.5,5.5); break;
            case "panel-right": c.rect(2,2.5,12,11); line(10,2.5,10,13.5); break;
            case "search": c.arc(7,7,4.25,0,Math.PI*2); c.moveTo(10.2,10.2); c.lineTo(13.5,13.5); break;
            case "pin":
                c.moveTo(6,2.5); c.lineTo(10,2.5); c.lineTo(9.5,6.5); c.lineTo(11.5,9);
                c.lineTo(4.5,9); c.lineTo(6.5,6.5); c.closePath(); line(8,9,8,14); break;
            case "clock": c.arc(8,8,5.75,0,Math.PI*2); c.moveTo(8,4.75); c.lineTo(8,8); c.lineTo(10.5,9.5); break;
            case "hash": line(6,2.5,5,13.5); line(11,2.5,10,13.5); line(2.5,6,13.5,6); line(2.5,10,13.5,10); break;
            case "calendar":
                c.rect(2.5,3.5,11,10); line(2.5,6.5,13.5,6.5); line(5.5,2,5.5,4.5); line(10.5,2,10.5,4.5); break;
            case "command":
                line(2.5,4,13.5,4); line(2.5,8,13.5,8); line(2.5,12,9,12); break;
            case "focus":
                line(2.5,5.5,2.5,2.5); line(2.5,2.5,5.5,2.5); line(10.5,2.5,13.5,2.5); line(13.5,2.5,13.5,5.5);
                line(13.5,10.5,13.5,13.5); line(13.5,13.5,10.5,13.5); line(5.5,13.5,2.5,13.5); line(2.5,13.5,2.5,10.5); break;
            case "link-back":
                c.moveTo(13,8); c.lineTo(5,8); line(8,4.5,4.5,8); line(4.5,8,8,11.5); line(2.5,3.5,2.5,12.5); break;
            case "info": c.arc(8,8,5.75,0,Math.PI*2); line(8,7.5,8,11); line(8,5,8,5.1); break;
            case "outline-list": line(2.5,4,13.5,4); line(5,8,13.5,8); line(7.5,12,13.5,12); break;
            case "sort": line(5,3,5,13); line(2.5,10.5,5,13); line(5,13,7.5,10.5); line(9,4,13.5,4); line(9,8,12.5,8); line(9,12,11,12); break;
            case "chevron-up": line(4,10,8,6); line(8,6,12,10); break;
            case "chevron-right": line(6,4,10,8); line(10,8,6,12); break;
            case "chevron-down": line(4,6,8,10); line(8,10,12,6); break;
            case "bold":
                line(4.5,2.5,4.5,13.5); line(4.5,2.5,8.5,2.5);
                c.bezierCurveTo(13,2.5,13,8,8.5,8); line(4.5,8,9,8);
                c.bezierCurveTo(14,8,14,13.5,9,13.5); line(9,13.5,4.5,13.5); break;
            case "italic": line(7,2.5,12,2.5); line(4,13.5,9,13.5); line(10,2.5,6,13.5); break;
            case "heading1":
            case "heading2":
                line(2,3.5,2,12.5); line(8,3.5,8,12.5); line(2,8,8,8);
                if(icon.name === "heading1") { line(11,8.5,12.5,7); line(12.5,7,12.5,13); }
                else { c.moveTo(10.5,8); c.bezierCurveTo(10.5,5.5,15,6,14,8.5); c.lineTo(10.5,13); c.lineTo(14,13); }
                break;
            case "list":
                line(6,4,14,4); line(6,8,14,8); line(6,12,14,12);
                line(2.5,4,2.6,4); line(2.5,8,2.6,8); line(2.5,12,2.6,12); break;
            case "task":
                c.rect(2,3,10,10); c.moveTo(4.5,7.5); c.lineTo(7,10); c.lineTo(14,3); break;
            case "code":
                line(5,4,1.5,8); line(1.5,8,5,12); line(11,4,14.5,8); line(14.5,8,11,12); line(9,2.5,7,13.5); break;
            case "link":
                c.moveTo(6.5,5.5); c.lineTo(8,4); c.bezierCurveTo(12,0,16,4,12,8); c.lineTo(10.5,9.5);
                c.moveTo(5.5,6.5); c.lineTo(4,8); c.bezierCurveTo(0,12,4,16,8,12); c.lineTo(9.5,10.5);
                line(5.5,10.5,10.5,5.5); break;
            }
            c.stroke();
        }
        Connections {
            target: icon
            function onNameChanged() { canvas.requestPaint(); }
            function onColorChanged() { canvas.requestPaint(); }
            function onWidthChanged() { canvas.requestPaint(); }
            function onHeightChanged() { canvas.requestPaint(); }
        }
    }
}
