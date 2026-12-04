pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// 统计图公共组件：输入真实统计数组 [{label, value}]，不自行制造数据。
Rectangle {
    id: chart
    property string chartTitle: ""
    property string description: ""
    property bool pie: true
    property var series: []
    readonly property var colors: ["#409eff", "#67c23a", "#e6a23c", "#f56c6c", "#909399", "#7367c9", "#22a6a1", "#c08457"]
    radius: 12
    color: "white"
    border.color: "#ebeef5"

    // 饼图最多显示八个扇区，其余真实分类合并为其他。
    readonly property var displayed: {
        if (!pie || series.length <= 8) return series
        let rows = series.slice(0, 7)
        let sum = 0
        for (let i = 7; i < series.length; i++) sum += series[i].value
        rows.push({label: "其他分类（" + (series.length - 7) + " 类）", value: sum})
        return rows
    }
    readonly property int total: {
        let sum = 0
        for (let row of displayed) sum += row.value
        return sum
    }
    readonly property int maxValue: {
        let max = 0
        for (let row of displayed) max = Math.max(max, row.value)
        return max
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 8
        Label { text: chart.chartTitle; font.pixelSize: 18; font.bold: true; color: "#303133" }
        Label { Layout.fillWidth: true; text: chart.description; wrapMode: Text.Wrap; color: "#909399" }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: chart.displayed.length === 0
            Label { anchors.centerIn: parent; text: "暂无可展示的统计数据"; color: "#909399" }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: chart.pie && chart.displayed.length > 0
            spacing: 12
            Canvas {
                id: pieCanvas
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                onAvailableChanged: if (available) requestPaint()
                onPaint: {
                    let ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    if (chart.total <= 0) return
                    let radius = Math.max(0, Math.min(width, height) / 2 - 8)
                    let start = -Math.PI / 2
                    for (let i = 0; i < chart.displayed.length; i++) {
                        let angle = chart.displayed[i].value / chart.total * 2 * Math.PI
                        ctx.beginPath()
                        ctx.moveTo(width / 2, height / 2)
                        ctx.arc(width / 2, height / 2, radius, start, start + angle, false)
                        ctx.closePath()
                        ctx.fillStyle = chart.colors[i % chart.colors.length]
                        ctx.fill()
                        start += angle
                    }
                }
                Connections {
                    target: chart
                    function onDisplayedChanged() { pieCanvas.requestPaint() }
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                spacing: 6
                Repeater {
                    model: chart.pie ? chart.displayed : []
                    delegate: RowLayout {
                        id: legend
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        Rectangle { width: 11; height: 11; radius: 2; color: chart.colors[legend.index % chart.colors.length] }
                        Label { Layout.fillWidth: true; text: legend.modelData.label; elide: Text.ElideRight; color: "#606266" }
                        Label { text: String(legend.modelData.value); color: "#303133" }
                    }
                }
            }
        }
        // 柱状图：用真实数据决定柱高，书名通过悬停提示查看。
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !chart.pie && chart.displayed.length > 0
            spacing: 6
            Repeater {
                model: chart.pie ? [] : chart.displayed
                delegate: ColumnLayout {
                    id: bar
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.max(0, Math.min(parent.width - 6, 40))
                            height: chart.maxValue > 0 ? Math.max(0, parent.height - 24) * bar.modelData.value / chart.maxValue : 0
                            radius: 4
                            color: "#409eff"
                            Label { anchors.bottom: parent.top; anchors.horizontalCenter: parent.horizontalCenter; text: String(bar.modelData.value) }
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: bar.modelData.label
                        elide: Text.ElideRight
                        color: "#606266"
                        ToolTip.visible: hover.hovered
                        ToolTip.text: bar.modelData.label
                        HoverHandler { id: hover }
                    }
                }
            }
        }
    }
}
