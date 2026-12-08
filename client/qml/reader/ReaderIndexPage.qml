pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

// 平台首页；导航栏在外层 ReaderHome 中，不会随首页内容滚动。
Page {
    id: indexPage
    signal browseBooksRequested()

    // 将当前公告的完整数据交给外层；页面栈由 ReaderHome 管理。
    signal announcementRequested(var announcement)
    signal bookRequested(var book)
    property var announcements: []
    property var newBooks: []
    property int announcementPage: 1
    ApiRequest { id:news; onSucceeded:function(data,meta) {
        indexPage.announcements=indexPage.announcements.concat(data.map(item=>({id:item.id,title:item.title,summary:item.body.slice(0,100),body:item.body,cover:"",time:item.published_at})))
        if(indexPage.announcementPage<meta.total_pages) { indexPage.announcementPage++; news.send("GET","/api/v1/announcements",{page:indexPage.announcementPage,page_size:100},null,false) }
    } }
    ApiRequest { id:recent; onSucceeded:function(data) { indexPage.newBooks=data } }
    Component.onCompleted: { news.send("GET","/api/v1/announcements",{page_size:100},null,false); recent.send("GET","/api/v1/books",{page_size:5},null,false) }
    background: Rectangle { color: "transparent" }

    ScrollView {
        id: homeScroll
        anchors.fill: parent
        clip: true

        // 内容宽度跟随可用宽度，不出现横向滚动条。
        contentWidth: availableWidth
        contentHeight: contentArea.height
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ScrollBar.vertical.policy: ScrollBar.AsNeeded

        Item {
            id: contentArea
            width: homeScroll.availableWidth
            // 至少填满视口；未来轮播、公告超出视口后自然形成长页面。
            height: homeContent.implicitHeight + 48

            ColumnLayout {
                id: homeContent
                anchors.top: parent.top
                anchors.topMargin: 24
                anchors.horizontalCenter: parent.horizontalCenter
                // 宽屏最多 1200，两侧保留空白；窄屏时跟随窗口收窄。
                width: Math.max(0, Math.min(1200, parent.width - 48))
                spacing: 20

                // 轮播组件由首页布局分配宽度，高度参考组件的 implicitHeight。
                BookCarousel {
                    Layout.fillWidth: true
                    banners: indexPage.newBooks.map(item=>({title:item.title,color:"#dce6ed",imageSource:"",bookId:item.id}))
                    onBookRequested:function(id) { let book=indexPage.newBooks.find(item=>item.id===id); if(book) indexPage.bookRequested(book) }

                }

                Label { text:news.error||recent.error; visible:text!==""; color:"#b42318"; textFormat:Text.PlainText }
                // 轮播下方展示公告标题和两列卡片。
                Label {
                    Layout.fillWidth: true
                    text: "图书管理规则公告"
                    font.pixelSize: 20
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: width < 700 ? 1 : 2
                    columnSpacing: 24
                    rowSpacing: 12

                    Repeater {
                        model: indexPage.announcements
                        delegate: AnnouncementCard {
                            id: announcementCard
                            required property var modelData
                            Layout.fillWidth: true
                            // 所有列等宽，避免标题长短影响布局。
                            Layout.preferredWidth: 1
                            announcementId: modelData.id
                            coverSource: modelData.cover
                            title: modelData.title
                            summary: modelData.summary
                            publishTime: modelData.time
                            onAnnouncementRequested: function(announcementId) {
                                // 卡片只报告 ID；它的数据对象中还包含详情所需的正文。
                                // 同时传出数据，外层就不必依赖首页内部的 Repeater。
                                indexPage.announcementRequested(announcementCard.modelData)
                            }
                        }
                    }
                }

            }
        }
    }
}
