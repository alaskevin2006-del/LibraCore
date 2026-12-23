pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import QtQuick.Dialogs as Dialogs

AdminDialog {
    id: editor

    property bool saving: false
    property bool can_edit: false
    property string error_message: ""
    property var categories: []
    property var old_book: null
    property url image_file: ""
    property string image_address: ""
    readonly property bool editing: old_book !== null

    signal submitted(var body)

    width: Math.min(800, parent.width - 30)
    height: Math.min(610, parent.height - 30)
    closePolicy: Popup.NoAutoClose
    title: editing ? "编辑图书资料" : "新增图书"

    function set_kinds(value) {
        kind_input.model = categories
        kind_input.currentIndex = categories.indexOf(value)
        kind_input.editText = value
    }

    // 分类列表可能在表单打开后才读完，更新选项时保留已输入的内容。
    onCategoriesChanged: if (visible) set_kinds(kind_input.editText)

    function open_book(book) {
        old_book = book
        image_file = ""
        image_address = ""
        error_message = ""
        const fields = book ?? ({})
        title_input.text = fields.title ?? ""
        author_input.text = fields.author ?? ""
        isbn_input.text = fields.isbn ?? ""
        publisher_input.text = fields.publisher ?? ""
        set_kinds(fields.category ?? "")
        const original_date = String(fields.published_on ?? "")
        date_input.text = /^\d{4}-\d{2}-\d{2}$/.test(original_date) ? original_date : ""
        date_input.old_text = date_input.text
        description_input.text = fields.description ?? ""
        open()
    }

    function text_or_null(text) {
        const value = text.trim()
        return value === "" ? null : value
    }

    function changed_fields(body) {
        const changes = {}
        for (const key of Object.keys(body)) {
            // 日期框没改过就跳过，避免把没收到的旧日期清空。
            if (key === "published_on" && date_input.text === date_input.old_text)
                continue
            let before = old_book[key] ?? null
            if (typeof before === "string")
                before = text_or_null(before)
            if (body[key] !== before)
                changes[key] = body[key]
        }
        return changes
    }

    function submit() {
        if (saving || (editing && !can_edit))
            return
        error_message = ""
        const title = title_input.text.trim()
        const author = author_input.text.trim()
        if (title === "" || author === "") {
            error_message = "请填写书名、作者和 ISBN"
            return
        }
        if (isbn_input.text.trim() === "") {
            error_message = "请填写 ISBN"
            return
        }
        if (!isbn_input.acceptableInput) {
            error_message = "ISBN 必须是 10 位或 13 位数字"
            return
        }
        const date_text = date_input.text.trim()
        if (date_text !== "") {
            const date = new Date(date_text + "T00:00:00Z")
            if (isNaN(date.getTime()) || date.toISOString().slice(0, 10) !== date_text || date_text.startsWith("0000")) {
                error_message = "请输入有效的出版日期，格式为 YYYY-MM-DD"
                return
            }
        }
        if (description_input.text.length > 2000) {
            error_message = "简介最多 2000 字符"
            return
        }
        const category = text_or_null(kind_input.editText)
        if (category !== null && category.length > 100) {
            error_message = "分类最多 100 个字符"
            return
        }

        const body = {
            title: title,
            author: author,
            isbn: isbn_input.text.trim(),
            publisher: text_or_null(publisher_input.text),
            category: category,
            published_on: date_text || null,
            description: text_or_null(description_input.text)
        }
        if (image_file != "" && cover.status === Image.Error) {
            error_message = "请选择有效的 JPG 或 PNG 图片"
            return
        }
        const payload = editing ? changed_fields(body) : body
        if (image_address !== "") payload.cover_url = image_address
        if (image_file == "" && Object.keys(payload).length === 0) {
            error_message = "没有修改内容"
            return
        }
        submitted(payload)
    }

    Dialogs.FileDialog {
        id: image_box
        title: "选择图书封面"
        nameFilters: ["图片 (*.jpg *.jpeg *.png)"]
        onAccepted: {
            editor.image_file = selectedFile
            editor.image_address = ""
            editor.error_message = ""
        }
    }

    contentItem: Basic.ScrollView {
        id: form_scroll
        clip: true
        contentWidth: availableWidth

        RowLayout {
            width: form_scroll.availableWidth
            spacing: 18

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                spacing: 10
                Rectangle {
                    Layout.preferredWidth: 144
                    Layout.preferredHeight: 200
                    radius: 8
                    color: "#eef3eb"
                    Image {
                        id: cover
                        anchors.fill: parent
                        anchors.margins: 4
                        sourceSize.width: 288
                        fillMode: Image.PreserveAspectFit
                        source: {
                            if (editor.image_file != "") return editor.image_file
                            if (editor.old_book && /^https:\/\//i.test(editor.old_book.cover_url))
                                return editor.old_book.cover_url
                            return ""
                        }
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: cover.status !== Image.Ready
                        text: {
                            if (cover.status === Image.Loading) return "图片加载中..."
                            if (cover.status === Image.Error) return "图片无法显示"
                            return "暂无封面"
                        }
                        color: "#62736b"
                    }
                }
                AdminButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: cover.source == "" ? "选择图片" : "更换图片"
                    enabled: !editor.saving
                    onClicked: image_box.open()
                }
            }

            GridLayout {
                columns: 2
                Layout.fillWidth: true

                Label { text: "书名 *" }
                AdminField {
                    id: title_input
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "作者 *" }
                AdminField {
                    id: author_input
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "ISBN *" }
                AdminField {
                    id: isbn_input
                    Layout.fillWidth: true
                    placeholderText: "10 位或 13 位数字"
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{10}([0-9]{3})?/ }
                    readOnly: editor.saving
                }
                Label { text: "出版社" }
                AdminField {
                    id: publisher_input
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "分类" }
                Basic.ComboBox {
                    id: kind_input
                    Layout.fillWidth: true
                    font.pixelSize: 14
                    editable: true
                    flat: true
                    enabled: !editor.saving
                    palette.window: "#f6f8f3"
                    palette.base: "#fffefa"
                    palette.text: "#203f36"
                    palette.button: "#eef3eb"
                    palette.buttonText: "#203f36"
                    palette.highlight: "#305e4d"
                    palette.highlightedText: "#fffefa"
                    palette.dark: "#536b60"
                    palette.mid: "#dce6da"
                    validator: RegularExpressionValidator { regularExpression: /.{0,100}/ }
                    background: Rectangle {
                        implicitWidth: 160
                        implicitHeight: 38
                        radius: 8
                        color: kind_input.enabled ? "#f6f8f3" : "#eef3eb"
                        border.color: kind_input.activeFocus ? "#305e4d" : "#dce6da"
                    }
                    delegate: Basic.ItemDelegate {
                        id: kind_option
                        required property int index
                        required property string modelData
                        width: kind_input.width
                        text: modelData
                        font: kind_input.font
                        highlighted: index === kind_input.highlightedIndex
                        palette.text: kind_input.palette.text
                        palette.highlightedText: kind_input.palette.highlightedText
                        background: Rectangle {
                            color: kind_option.highlighted ? "#305e4d" : "#f6f8f3"
                        }
                    }
                }
                Label { text: "出版日期\n（YYYY-MM-DD）" }
                AdminField {
                    id: date_input
                    property string old_text: ""
                    Layout.fillWidth: true
                    maximumLength: 10
                    readOnly: editor.saving
                }
                Label { text: "简介"; Layout.alignment: Qt.AlignTop }
                Basic.TextArea {
                    id: description_input
                    textFormat: TextEdit.PlainText
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    wrapMode: TextEdit.Wrap
                    readOnly: editor.saving
                    color: "#203f36"
                    background: Rectangle {
                        radius: 8
                        color: description_input.readOnly ? "#eef3eb" : "#f6f8f3"
                        border.color: description_input.activeFocus ? "#305e4d" : "#dce6da"
                    }
                }
            }
        }
    }
    footer: RowLayout {
        spacing: 8
        Label {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.leftMargin: 12
            text: editor.error_message
            textFormat: Text.PlainText
            color: "#b3261e"
            wrapMode: Text.Wrap
        }
        AdminButton {
            text: "取消"
            enabled: !editor.saving
            onClicked: editor.close()
        }
        AdminButton {
            Layout.rightMargin: 12
            Layout.bottomMargin: 12
            Layout.topMargin: 12
            main_button: true
            text: editor.saving ? "保存中…" : "保存"
            enabled: !editor.saving && (!editor.editing || editor.can_edit)
            onClicked: editor.submit()
        }
    }
}
