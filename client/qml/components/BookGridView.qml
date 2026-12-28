pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

// 图书网格只负责排列卡片，不处理网络请求和分页。
Item {
    id: root

    // 与原来的 BookListView 保持相同接口，方便后续替换。
    // 大厅和收藏页提供书名与封面地址，旧书缺图时地址为空。
    property var bookModel: null
    signal bookClicked(int index)
    //GridView自带滚动功能
    GridView {
        id: grid
        anchors.fill: parent
        anchors.rightMargin: 12
        clip: true
        model: root.bookModel

        // 宽屏三列，较窄时两列，特别窄时一列。
        // 每个格子都一样宽，窗口变化时自动重新排列。
        property int columns: width >= 780 ? 3 : width >= 400 ? 2 : 1
        cellWidth: width / columns
        cellHeight: 330

        // 只允许上下滚动，到达边缘后停止，不拉出多余空白。
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds

        // 每条图书数据套用这份模板，生成一张 BookCard。
        delegate: Item {
            id: bookItem

            // GridView 从当前数据中提供书名和下标，下标从 0 开始。
            required property string bookTitle
            required property string cover_url
            required property int index

            width: grid.cellWidth
            height: grid.cellHeight

            // 显示单本图书并转发点击事件
            BookCard {
                anchors.fill: parent
                // 格子四周各留 10，卡片之间就有 20 的间隔。
                anchors.margins: 10
                bookTitle: bookItem.bookTitle
                coverColor: ["#e2ede1", "#f6ead3", "#e1edee", "#f4e5dc"][Math.max(0, bookItem.index) % 4]

                coverSource: /^https:\/\//i.test(bookItem.cover_url) ? bookItem.cover_url : ""

                // 把当前图书的下标交给页面，由页面决定如何打开详情。
                onClicked: root.bookClicked(bookItem.index)
            }
        }

        ScrollBar.vertical: ScrollBar {
            policy: ScrollBar.AsNeeded
        }
    }

    // 加载和错误提示由外层页面负责，这里只处理空列表展示。
    Label {
        anchors.centerIn: parent
        text: "没有找到符合条件的图书"
        color: "#62736b"
        visible: grid.count === 0
    }
}
