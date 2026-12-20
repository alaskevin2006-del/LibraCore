#pragma once
#include <QObject>
#include <QFile>
#include <QByteArray>
#include <QString>
#include <QUrl>
#include <QStringDecoder>
#include <QVariantMap>
#include <QtQml/qqmlregistration.h>

#ifdef Q_OS_WIN
#include <qt_windows.h>
#endif

// Excel 保存的 CSV 可能是 UTF-8 或 GBK。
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
        if (decoder.hasError()) {
#ifdef Q_OS_WIN
            // Windows 的 936 代码页对应简体中文 GBK。
            content.resize(bytes.size());
            int length = MultiByteToWideChar(936, MB_ERR_INVALID_CHARS, bytes.constData(),
                                             bytes.size(), reinterpret_cast<wchar_t *>(content.data()), content.size());
            if (length == 0)
                return {{"error", tr("无法识别 CSV 编码")}};
            content.resize(length);
#else
            QStringDecoder gbk("GBK", QStringConverter::Flag::Stateless);
            if (!gbk.isValid())
                return {{"error", tr("请使用 UTF-8 CSV")}};
            content = gbk(bytes);
            if (gbk.hasError())
                return {{"error", tr("无法识别 CSV 编码")}};
#endif
        }
        if (content.contains(QChar::Null))
            return {{"error", tr("请使用 CSV 文件")}};
        return {{"error", QString()}, {"text", content}};
    }
};
