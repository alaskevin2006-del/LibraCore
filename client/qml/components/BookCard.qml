import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 单本图书的显示组件，不请求接口，也不直接打开详情页。
Rectangle {
    id: card
    implicitWidth: 220
    implicitHeight: 310
    radius: 12
    color: hover.hovered ? "#eef3eb" : "#fffefa"
    border.width: 1
    border.color: activeFocus ? "#305e4d" : "#dce6da"

    // 外部输入：书名和图片地址。未提供图片时显示统一占位。
    property color coverColor: "#e2ede1"
    property string bookTitle: ""
    property url coverSource: ""

    // 输出：只报告卡片被点击，外层决定打开哪本书的详情。
    signal clicked()

    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    // 点击与列表拖动由手势系统区分，不用自己计算鼠标位移。
    TapHandler { onTapped: card.clicked() }

    // 除鼠标外，也可以用 Tab 选中，再按回车或空格打开。
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: bookTitle
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()

    // 排列图书封面和书名
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 12

        // 上方封面占据书名之外的剩余空间。
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: card.coverColor

            Image {
                id: cover
                anchors.fill: parent
                // 图片内缩，保留底板圆角；不额外使用复杂的图片蒙版。
                anchors.margins: 6
                source: card.coverSource
                //异步加载
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                visible: status === Image.Ready
            }

            Label {
                anchors.centerIn: parent
                text: "暂无封面"
                font.pixelSize: 13
                color: "#62736b"
                // 未设置、加载中或加载失败时均保留占位。
                visible: cover.status !== Image.Ready
            }
        }

        // 显示图书名称
        Label {
            Layout.fillWidth: true
            Layout.bottomMargin: 4
            text: card.bookTitle
            textFormat: Text.PlainText
            font.family: "SimSun"
            font.bold: true
            font.pixelSize: 17
            color: "#203f36"
            // 书名一行显示，过长的部分用省略号代替。
            elide: Text.ElideRight
        }
    }
}
