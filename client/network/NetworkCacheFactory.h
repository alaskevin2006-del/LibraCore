#pragma once

#include <QNetworkAccessManager>
#include <QNetworkDiskCache>
#include <QQmlNetworkAccessManagerFactory>
#include <QStandardPaths>

class NetworkCacheFactory final : public QQmlNetworkAccessManagerFactory
{
public:
    QNetworkAccessManager *create(QObject *parent) override
    {
        auto *manager = new QNetworkAccessManager(parent);
        const auto root = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
        if (root.isEmpty())
            return manager;

        auto *cache = new QNetworkDiskCache(manager);
        cache->setCacheDirectory(root + QStringLiteral("/images"));
        cache->setMaximumCacheSize(200 * 1024 * 1024);
        manager->setCache(cache);
        return manager;
    }
};
