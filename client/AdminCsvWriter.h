#pragma once
#include <QObject>
#include <QString>
#include <QUrl>
#include <QSaveFile>
#include <QByteArray>
#include <QIODevice>
#include <QtQml/qqmlregistration.h>

// 仅负责把已经生成的 CSV 内容写到用户选择的本地文件。
class AdminCsvWriter : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit AdminCsvWriter(QObject *parent = nullptr) : QObject(parent) {}

    // 成功返回空字符串；失败返回错误原因。
    Q_INVOKABLE QString save(const QUrl &url, const QString &csv)
    {
        if (!url.isLocalFile() || !url.toLocalFile().endsWith(".csv", Qt::CaseInsensitive))
            return tr("请选择本地 .csv 文件");
        QSaveFile file(url.toLocalFile());
        if (!file.open(QIODevice::WriteOnly))
            return file.errorString();
        // UTF-8 BOM 便于 Excel 识别中文编码；QSaveFile 防止写入失败留下半个文件。
        QByteArray bytes = QByteArray::fromHex("EFBBBF") + csv.toUtf8();
        if (file.write(bytes) != bytes.size()) {
            file.cancelWriting();
            return file.errorString();
        }
        if (!file.commit())
            return file.errorString();
        return {};
    }
};
