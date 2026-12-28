#pragma once

#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QVariantMap>
#include <QUrl>

class QNetworkReply;
class QHttpMultiPart;

class ApiClient : public QObject {
    Q_OBJECT
public:
    // 定义网络响应结构
    struct Response {
        int status = 0;
        QJsonDocument json;
        QString errorKind;
        QString code;
        QString message;

        QVariantMap toVariantMap() const;
    };

    static ApiClient &instance();

    // 管理登录令牌
    Q_INVOKABLE bool setAccessToken(const QString &token);
    Q_INVOKABLE void clearAccessToken();
    // 提供图片上传接口
    Q_INVOKABLE QString upload_image(const QUrl &file_url);
    // 提供通用请求接口
    Q_INVOKABLE QString request(const QString &method, const QString &path,
                                const QVariantMap &query = {}, const QVariant &body = {},
                                bool requiresAuth = false);

    // The reply is deleted automatically after finished(). Read it in that signal's handler.
    QNetworkReply *send(const QByteArray &method, const QString &path, const QVariantMap &query,
                        const QJsonDocument &body = {}, bool requiresAuth = false,
                        QHttpMultiPart *image = nullptr);
    static Response readResponse(QNetworkReply &reply);

signals:
    // 向QML发送请求编号和结果
    void requestFinished(const QString &id, const QVariantMap &result);

// 保存网络管理器和登录状态
private:
    explicit ApiClient(QObject *parent) : QObject(parent) {}

    QNetworkAccessManager manager;
    QByteArray accessToken;
};
