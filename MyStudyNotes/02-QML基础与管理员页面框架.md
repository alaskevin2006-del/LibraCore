# 02 QML 基础与管理员页面框架

## 先学会读出界面

QML 文件的大括号里描述有哪些界面对象和属性。下面这行创建一个“新增图书”按钮。**属性**就是对象身上的数据，例如文字、是否可点击或当前页码。按钮内还可以写点击时运行的 JS 代码。 [BookPage.qml](../client/qml/admin/BookPage.qml)

```qml
AdminButton { main_button: true; text: "＋ 新增图书"; onClicked: editor.open_book(null) }
```

- `text` 决定按钮显示什么，`main_button: true` 让它使用主要操作的样式。
- `onClicked` 意为“按钮发出点击消息以后”。这种通知叫**信号**，接到信号后执行的代码叫**处理器**。这里处理器调用编辑器的 `open_book(null)`，用 `null` 表示没有要编辑的旧书目，打开一份空表单。
- `editor` 是图书编辑器实例的 `id`。QML 的 `id` 是在这个文件的组件内部引用对象用的名字。接口里的 `id` 通常是记录编号，例如书目编号，同一个单词在两处表示不同东西。

| 常见的 QML 写法 | 放到当前代码里怎样理解 |
| --- | --- |
| `property int next_book_page: 1` | 新建一个整数属性，记录自动查询要读取的批次页码，从 1 开始。`bool` 是 `true/false`，`var` 可以放列表或一条记录 |
| `enabled: !page.busy` | `!` 表示取反。页面在忙时 `busy` 为真，按钮就禁用。这样的式子会跟着依赖值更新，叫**属性绑定**。用 JS 直接给一个已绑定的普通属性赋值，可能会替换原来的绑定 |
| `readonly property bool saving: save_request !== ""` | `readonly` 表示其他代码用这条式子的结果，不能直接修改它。写操作还在等待时有请求编号，式子就得到 `true` |
| `RowLayout`、`ColumnLayout` | 前者横着摆控件，后者竖着摆。`Layout.fillWidth: true` 告诉布局可以把分到的宽度给这个控件 |
| `anchors.fill: parent` | 用四条边把当前对象贴到父对象边缘。比如管理主页的外层布局铺满整个页面。由 `RowLayout` 等管理的子项用 `Layout.*` 控制尺寸 |
| `Component`、`Loader` | `Component` 是“怎么创建一页”的描述。`Loader` 根据当前选择把某一页真的创建出来。`page_loader.item` 指它目前装好的页面 |

## QML 里常遇到的几种 JS 写法

| 写法 | 具体读法 |
| --- | --- |
| `section === "books"` | 严格比较两边是否相等。`!==` 读成“不相等” |
| `page_saving \|\| section === now_section` | 前一项或后一项为真即可。`&&` 要求两项都成立，例如管理馆藏要求书目满足条件且页面空闲 |
| `book.title ?? ""` | 若书名是 `null` 或 `undefined`，用空字符串。前者常用于明确传空，后者通常表示原数据没有这个字段 |
| `{ key: "books", label: "图书管理" }` | 一个带名字的记录，JS 叫**对象**。用 `item.key` 取出程序使用的菜单名。用 `[ … ]` 包住多条记录则构成数组 |
| `let index = status_box.currentIndex` | 用 `let` 创建临时变量，把借阅状态下拉框的当前选项编号存进去。`const` 用于当前这段代码不重新给变量赋值的情况 |

自定义的变量和函数用下划线分词，例如 `now_section` 和 `open_page()`。Qt 自带的名字按原样写，例如 `onClicked`。还要留意 QML 组件文件用大写字母开头，才能用 `BookPage { ... }` 这种写法来创建页面。

## 点击“读者管理”后发生什么

`AdminHome.qml` 一开始把 `now_section` 设为 `"home"`。`ReaderNavigation` 是上面的导航条，一条菜单有 `key` 和 `label`，例如 `readers` 是程序使用的名字，“读者管理”是用户看到的文字。点击后，共用导航通知外层 `pageRequested("readers")`。[AdminHome.qml](../client/qml/admin/AdminHome.qml) · [ReaderNavigation.qml](../client/qml/components/ReaderNavigation.qml)

```qml
onPageRequested: function(section) { admin_home.open_page(section) }
```

```js
function open_page(section) {
    if (page_saving || section === now_section) return
    now_section = section
}
```

1. 上面的 `section` 收到 `"readers"`，被传给 `open_page()`。
2. `||` 表示“或者”。如果当前页面在保存，或者已经在读者页，就用 `return` 提前结束。保存期间导航本身也会禁用。
3. `now_section` 变成 `"readers"` 后，导航的高亮以及 `Loader.sourceComponent` 都重新计算。`Loader` 选中 `reader_part` 并创建读者页。
4. 读者页创建完成后运行 `Component.onCompleted: load_readers()`。切离后再次打开通常会重新创建页面，所以这个函数可能再次执行。[ReaderPage.qml](../client/qml/admin/ReaderPage.qml)

四项菜单都经过这个入口。`home` 进入 `AdminStart` 并调用 `reload_data()`，`books` 进入 `BookPage` 并调用 `load_books()`，`readers` 进入 `ReaderPage` 并调用 `load_readers()`，`loans` 进入 `LoanPage` 并同时调用 `load_loans()` 与 `load_reader_list()`。首页快捷入口也发信号交给同一个 `open_page()`。 [AdminHome.qml](../client/qml/admin/AdminHome.qml)

## 一条接口数据怎样变成一行列表

`ListView` 是显示列表的控件。**模型**是“交给列表的数据”，**委托**是“每一行画成什么样”的模板。图书管理页向 `ListModel` 加入带 `book_title` 等字段的记录，再由每一行的 `required property string book_title` 接收对应字段。 `required` 是“创建这一行时必须有这个属性”。[BookPage.qml](../client/qml/admin/BookPage.qml)

读者和借阅页使用 JS 数组。**数组**是一组按顺序存放的值，用 `[0]` 访问第一条。把这种数组交给列表，行里的 `modelData` 就是当前这条记录，例如 `row.modelData.display_name` 读取读者姓名。单独改普通 JS 数组里面的元素时，QML 的列表绑定未必知道发生了变化。导入页先复制数组，再把新数组赋回属性，让绑定随之更新。 [ReaderPage.qml](../client/qml/admin/ReaderPage.qml) · [CsvIn.qml](../client/qml/admin/CsvIn.qml)

**练习**　从 `ReaderNavigation` 的 `onPageRequested` 找到创建借阅页的那条判断。再找到借阅页的 `Component.onCompleted`，看进入时实际启动了哪两次查询。
