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
    // 图书馆须知，沿用原卡片和详情页的数据格式。
    property var announcements: [
        {
            id: "1", title: "借阅规则", summary: "了解借阅流程，开启阅读之旅。", cover: Qt.resolvedUrl("../../resources/guides/borrow.jpg"), time: "",
            body: "1. 读者登录个人账号后，即可浏览馆藏图书并进行借阅。\n\n2. 仅可借阅当前有可用库存的图书。\n\n3. 每位读者最多同时借阅 5 本书。\n\n4. 每本图书的默认借阅期限为一个月，具体以系统显示的应还日期为准。\n\n5. 借阅成功后，可在「我的借阅」中查看借阅记录及归还期限。"
        },
        {
            id: "2", title: "归还须知", summary: "按时归还图书，让好书继续流转。", cover: Qt.resolvedUrl("../../resources/guides/return.jpg"), time: "",
            body: "1. 请在规定的借阅期限内将图书归还至图书馆。\n\n2. 归还时请确保图书完整，并由管理员办理归还手续。\n\n3. 超过应还日期仍未归还的图书，系统将标记为已逾期。\n\n4. 请及时关注「我的借阅」中的逾期提醒，尽快归还逾期图书。"
        },
        {
            id: "3", title: "图书爱护", summary: "珍惜每一本书，延续知识的温度。", cover: Qt.resolvedUrl("../../resources/guides/care.jpg"), time: "",
            body: "1. 请妥善保管所借图书，保持书籍整洁、完整。\n\n2. 请勿在图书上涂写、标记、折页或撕毁书页。\n\n3. 请避免图书受潮、污损及其他人为损坏。\n\n4. 如发现图书破损或不慎遗失，请及时联系图书管理员处理。"
        },
        {
            id: "4", title: "入馆须知", summary: "文明阅读，共享安静舒适的空间。", cover: Qt.resolvedUrl("../../resources/guides/visit.jpg"), time: "",
            body: "1. 请保持馆内安静，将手机调至静音或振动模式。\n\n2. 请保持阅读区域整洁，自觉维护公共环境。\n\n3. 请爱护馆内公共设施，合理使用阅读座位。\n\n4. 请遵守图书馆管理规定，共同营造良好的阅读氛围。"
        }
    ]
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
            height: Math.max(homeScroll.availableHeight, homeContent.implicitHeight + 48)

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
                    // 模拟轮播数据，后续由接口提供标题和关联图书。
                    banners: [
                        { title: "在文字里栖息", category: "文学", tagline: "翻开一页，遇见另一个自己。", imageSource: Qt.resolvedUrl("../../resources/carousel/literature.jpg"), bookId: "1" },
                        { title: "探索未知宇宙", category: "科学", tagline: "从一个疑问，出发去往星辰。", alignBottom: true, imageSource: Qt.resolvedUrl("../../resources/carousel/science.jpg"), bookId: "2" },
                        { title: "翻开千年往事", category: "历史", tagline: "从一页书，走进一座古城。", mirrorPhoto: true, imageSource: Qt.resolvedUrl("../../resources/carousel/history.jpg"), bookId: "3" }
                    ]
                }

                // 轮播下方展示公告标题和两列卡片。
                Label {
                    Layout.fillWidth: true
                    text: "图书馆须知"
                    font.pixelSize: 27
                    font.family: "SimSun"
                    font.bold: true
                    color: "#203f36"
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }

                // 按网格展示首页公告
                GridLayout {
                    Layout.fillWidth: true
                    columns: width < 700 ? 1 : 2
                    columnSpacing: 24
                    rowSpacing: 12

                    Repeater {
                        model: indexPage.announcements
                        delegate: AnnouncementCard {
                            id: announcementCard
                            required property int index
                            coverColor: ["#e2ede1", "#f6ead3", "#e1edee", "#f4e5dc"][index % 4]
                            required property var modelData
                            Layout.fillWidth: true
                            // 所有列等宽，避免标题长短影响布局。
                            Layout.preferredWidth: 1
                            announcementId: modelData.id
                            coverSource: modelData.cover
                            title: modelData.title
                            summary: modelData.summary
                            publishTime: modelData.time
                            // 根据卡片编号打开对应公告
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
