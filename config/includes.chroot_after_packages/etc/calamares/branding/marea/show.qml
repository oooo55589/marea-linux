import QtQuick 2.15

Rectangle {
    color: "#F3F8F8"
    function onActivate() {}
    function onLeave() {}
    Image { anchors.fill: parent; source: "bienvenida.png"; fillMode: Image.PreserveAspectCrop; opacity: 0.55 }
    Text {
        anchors.centerIn: parent
        width: parent.width * 0.7
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: "#17323F"
        font.family: "EB Garamond"; font.italic: true; font.pointSize: 24
        text: "Copiando Marea al disco. La IA local ocupa 2,5 GB: es la parte que más tarda."
    }
}
