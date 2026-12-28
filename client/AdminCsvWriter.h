#pragma once
#include <QObject>
#include <QString>
#include <QUrl>
#include <QSaveFile>
#include <QByteArray>
#include <QIODevice>
#include <QtQml/qqmlregistration.h>

class AdminCsvWriter : public QObject
{
    Q_OBJECT
    QML_ELEMENT
public:
    explicit AdminCsvWriter(QObject *parent = nullptr) : QObject(parent) {}

    Q_INVOKABLE QString save(const QUrl &url, const QString &csv)
    {
        if (!url.isLocalFile() || !url.toLocalFile().endsWith(".csv", Qt::CaseInsensitive))
            return tr("请选择本地 .csv 文件");
        QSaveFile file(url.toLocalFile());
        if (!file.open(QIODevice::WriteOnly))
            return file.errorString();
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
