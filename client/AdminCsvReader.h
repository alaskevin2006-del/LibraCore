#pragma once
#include <QObject>
#include <QFile>
#include <QByteArray>
#include <QString>
#include <QUrl>
#include <QStringDecoder>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

// 只读取本地 UTF-8 文本，不访问数据库，也不执行任何写入操作。
class AdminCsvReader : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit AdminCsvReader(QObject *parent = nullptr) : QObject(parent) {}

    Q_INVOKABLE QVariantMap read(const QUrl &url)
    {
        if (!url.isLocalFile() || !url.toLocalFile().endsWith(".csv", Qt::CaseInsensitive))
            return {{"error", tr("请选择本地 CSV 文件")}};
        QFile file(url.toLocalFile());
        if (!file.open(QIODevice::ReadOnly))
            return {{"error", file.errorString()}};
        constexpr qint64 limit = 2 * 1024 * 1024;
        QByteArray bytes = file.read(limit + 1);
        if (file.error() != QFileDevice::NoError)
            return {{"error", file.errorString()}};
        if (bytes.size() > limit)
            return {{"error", tr("CSV 文件不能超过 2 MiB")}};
        if (bytes.startsWith(QByteArray::fromHex("EFBBBF")))
            bytes.remove(0, 3);
        QStringDecoder decoder(QStringDecoder::Utf8, QStringConverter::Flag::Stateless);
        QString content = decoder(bytes);
        if (decoder.hasError() || content.contains(QChar::Null))
            return {{"error", tr("请将文件保存为有效的 UTF-8 CSV")}};
        return {{"error", QString()}, {"text", content}};
    }
};
