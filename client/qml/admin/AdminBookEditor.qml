pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "AdminValidation.js" as Validation

AdminDialog {
    id: editor

    property bool saving: false
    property bool canEdit: false
    property string errorMessage: ""
    property var categories: []
    property var originalBook: null
    readonly property bool editing: originalBook !== null

    signal submitted(var body)

    width: Math.min(620, parent.width - 30)
    height: Math.min(540, parent.height - 30)
    closePolicy: Popup.NoAutoClose
    title: editing ? "编辑图书资料" : "新增图书"

    function updateCategoryChoices(value) {
        categoryInput.model = categories
        categoryInput.currentIndex = categories.indexOf(value)
        categoryInput.editText = value
    }

    // 分类列表可能在表单打开后才读完，更新选项时保留已输入的内容。
    onCategoriesChanged: if (visible) updateCategoryChoices(categoryInput.editText)

    function openForBook(book) {
        originalBook = book
        errorMessage = ""
        const fields = book ?? ({})
        titleInput.text = fields.title ?? ""
        authorInput.text = fields.author ?? ""
        isbnInput.text = fields.isbn ?? ""
        publisherInput.text = fields.publisher ?? ""
        updateCategoryChoices(fields.category ?? "")
        const rawDate = String(fields.published_on ?? "")
        dateInput.text = /^\d{4}-\d{2}-\d{2}$/.test(rawDate) ? rawDate : ""
        dateInput.initialText = dateInput.text
        descriptionInput.text = fields.description ?? ""
        open()
    }

    function optionalText(text) {
        const value = text.trim()
        return value === "" ? null : value
    }

    function changedFields(body) {
        const changes = {}
        for (const key of Object.keys(body)) {
            // 日期框没改过就跳过，避免把没收到的旧日期清空。
            if (key === "published_on" && dateInput.text === dateInput.initialText)
                continue
            let before = originalBook[key] ?? null
            if (typeof before === "string")
                before = optionalText(before)
            if (body[key] !== before)
                changes[key] = body[key]
        }
        return changes
    }

    function submit() {
        if (saving || (editing && !canEdit))
            return
        errorMessage = ""
        const title = titleInput.text.trim()
        const author = authorInput.text.trim()
        if (title === "" || author === "") {
            errorMessage = "请填写书名和作者"
            return
        }
        errorMessage = Validation.publicationDateError(dateInput.text.trim())
        if (errorMessage !== "")
            return
        if (descriptionInput.text.length > 2000) {
            errorMessage = "简介最多 2000 字符"
            return
        }
        const category = optionalText(categoryInput.editText)
        if (category !== null && category.length > 100) {
            errorMessage = "分类最多 100 个字符"
            return
        }

        const body = {
            title: title,
            author: author,
            isbn: optionalText(isbnInput.text),
            publisher: optionalText(publisherInput.text),
            category: category,
            published_on: optionalText(dateInput.text),
            description: optionalText(descriptionInput.text)
        }
        const payload = editing ? changedFields(body) : body
        if (Object.keys(payload).length === 0) {
            errorMessage = "没有修改内容"
            return
        }
        submitted(payload)
    }

    contentItem: ScrollView {
        id: formScroll
        clip: true
        contentWidth: availableWidth

        ColumnLayout {
            width: formScroll.availableWidth
            spacing: 8

            GridLayout {
                columns: 2
                Layout.fillWidth: true

                Label { text: "书名 *" }
                AdminField {
                    id: titleInput
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "作者 *" }
                AdminField {
                    id: authorInput
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "ISBN" }
                AdminField {
                    id: isbnInput
                    Layout.fillWidth: true
                    maximumLength: 20
                    readOnly: editor.saving
                }
                Label { text: "出版社" }
                AdminField {
                    id: publisherInput
                    Layout.fillWidth: true
                    maximumLength: 255
                    readOnly: editor.saving
                }
                Label { text: "分类" }
                ComboBox {
                    id: categoryInput
                    Layout.fillWidth: true
                    editable: true
                    enabled: !editor.saving
                    validator: RegularExpressionValidator { regularExpression: /.{0,100}/ }
                }
                Item {}
                Label {
                    Layout.fillWidth: true
                    text: "可选择已有分类，也可输入新分类或留空"
                    color: "#909399"
                    wrapMode: Text.Wrap
                }
                Label { text: "出版日期" }
                AdminField {
                    id: dateInput
                    property string initialText: ""
                    Layout.fillWidth: true
                    maximumLength: 10
                    placeholderText: "YYYY-MM-DD，可留空"
                    readOnly: editor.saving
                }
                Label { text: "简介"; Layout.alignment: Qt.AlignTop }
                TextArea {
                    id: descriptionInput
                    textFormat: TextEdit.PlainText
                    Layout.fillWidth: true
                    Layout.preferredHeight: 120
                    wrapMode: TextEdit.Wrap
                    readOnly: editor.saving
                }
            }
            Label {
                Layout.fillWidth: true
                text: editor.errorMessage
                visible: text !== ""
                color: "#b3261e"
                wrapMode: Text.Wrap
            }
        }
    }
    footer: DialogButtonBox {
        alignment: Qt.AlignRight
        padding: 12
        background: Rectangle { color: "transparent" }

        AdminButton {
            text: "取消"
            enabled: !editor.saving
            onClicked: editor.close()
            DialogButtonBox.buttonRole: DialogButtonBox.ActionRole
        }
        AdminButton {
            primaryAction: true
            text: editor.saving ? "保存中…" : "保存"
            enabled: !editor.saving && (!editor.editing || editor.canEdit)
            onClicked: editor.submit()
            DialogButtonBox.buttonRole: DialogButtonBox.ActionRole
        }
    }
}
