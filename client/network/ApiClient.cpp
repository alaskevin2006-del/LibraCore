#include "ApiClient.h"

#include <QCoreApplication>
#include <QJsonObject>
#include <QFile>
#include <QHttpMultiPart>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QTimer>
#include <QUuid>

// 获取全局共享的网络客户端
ApiClient &ApiClient::instance()
{
    static auto *client = new ApiClient(QCoreApplication::instance());
    return *client;
}

// 校验并保存登录令牌
bool ApiClient::setAccessToken(const QString &token)
{
    static const QRegularExpression bearerToken(QStringLiteral("\\A[A-Za-z0-9._~+/-]+=*\\z"));
    if (!bearerToken.match(token).hasMatch())
        return false;
    accessToken = token.toLatin1();
    return true;
}

// 清除登录令牌
void ApiClient::clearAccessToken()
{
    accessToken.clear();
}

// 构建请求地址和查询参数
QNetworkReply *ApiClient::send(const QByteArray &method, const QString &path,
                               const QVariantMap &query, const QJsonDocument &body,
                               bool requiresAuth, QHttpMultiPart *image)
{
    QUrl url(qEnvironmentVariable("LIBRACORE_API_URL", "https://124.221.230.69:18444"), QUrl::StrictMode);
    if (!url.isValid() || (url.scheme() != "http" && url.scheme() != "https")
        || url.host().isEmpty() || !url.userInfo().isEmpty()
        || !path.startsWith('/') || path.startsWith("//") || path.contains('?') || path.contains('#'))
        return nullptr;

    url.setPath(path);
    url.setFragment({});
    QByteArray encodedQuery;
    for (auto it = query.cbegin(); it != query.cend(); ++it) {
        if (!encodedQuery.isEmpty())
            encodedQuery += '&';
        encodedQuery += QUrl::toPercentEncoding(it.key()) + '='
                        + QUrl::toPercentEncoding(it.value().toString());
    }
    url.setQuery(QString::fromLatin1(encodedQuery), QUrl::StrictMode);

    QNetworkRequest request(url);
    request.setRawHeader("Accept", "application/json, application/problem+json");
    request.setTransferTimeout(15000);
    request.setAttribute(QNetworkRequest::AutoDeleteReplyOnFinishAttribute, true);
    // 按接口要求设置请求头
    if (requiresAuth || method != "GET")
        request.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::ManualRedirectPolicy);
    if (requiresAuth && !accessToken.isEmpty())
        request.setRawHeader("Authorization", "Bearer " + accessToken);

    if (image)
        return manager.post(request, image);

    const QByteArray payload = body.isNull() ? QByteArray() : body.toJson(QJsonDocument::Compact);
    if (!payload.isEmpty())
        request.setHeader(QNetworkRequest::ContentTypeHeader, "application/json");

    // 按请求方法发送网络请求
    if (method == "GET" && body.isNull())
        return manager.get(request);
    if (method == "POST")
        return manager.post(request, payload);
    if (method == "PUT")
        return manager.put(request, payload);
    if (method == "PATCH")
        return manager.sendCustomRequest(request, method, payload);
    if (method == "DELETE" && body.isNull())
        return manager.deleteResource(request);
    return nullptr;
}

// 读取响应并解析服务器返回的内容
ApiClient::Response ApiClient::readResponse(QNetworkReply &reply)
{
    Response response;
    response.status = reply.attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const auto bytes = reply.isOpen() ? reply.readAll() : QByteArray();
    QJsonParseError parseError;
    if (!bytes.isEmpty())
        response.json = QJsonDocument::fromJson(bytes, &parseError);

    // 区分接口错误、网络错误和响应格式错误
    if (response.status >= 300) {
        response.errorKind = "http";
        response.code = response.json.object().value("code").toString();
        response.message = response.code.isEmpty()
            ? tr("请求失败（HTTP %1）").arg(response.status)
            : tr("请求失败（HTTP %1，%2）").arg(response.status).arg(response.code);
    } else if (reply.error() != QNetworkReply::NoError || response.status < 200) {
        response.errorKind = "network";
        response.message = tr("连接失败，请检查网络后重试");
        if (reply.error() == QNetworkReply::TimeoutError)
            response.message = tr("连接超时，请稍后重试");
    } else if ((response.status != 204 && response.status != 205 && response.json.isNull())
               || parseError.error != QJsonParseError::NoError) {
        response.errorKind = "json";
        response.message = tr("服务器响应格式错误：需要有效的 JSON");
    }
    return response;
}

// 将响应转换为QML可读取的字段
QVariantMap ApiClient::Response::toVariantMap() const
{
    return {
        {"ok", errorKind.isEmpty()},
        {"status", status},
        {"body", json.toVariant()},
        {"errorKind", errorKind},
        {"code", code},
        {"message", message}
    };
}

// 准备图片上传请求
QString ApiClient::upload_image(const QUrl &file_url)
{
    auto *image = new QHttpMultiPart(QHttpMultiPart::FormDataType);
    auto *file = new QFile(file_url.toLocalFile(), image);
    if (!file->open(QIODevice::ReadOnly)) {
        delete image;
        return {};
    }

    // 上传接口只收一个名为 file 的图片文件。
    QHttpPart part;
    part.setRawHeader("Content-Disposition", "form-data; name=\"file\"; filename=\"cover.jpg\"");
    part.setRawHeader("Content-Type", "image/jpeg");
    if (file->fileName().endsWith(".png", Qt::CaseInsensitive)) {
        part.setRawHeader("Content-Disposition", "form-data; name=\"file\"; filename=\"cover.png\"");
        part.setRawHeader("Content-Type", "image/png");
    }
    part.setBodyDevice(file);
    image->append(part);
    auto *reply = send("POST", "/api/v1/uploads/images", {}, {}, true, image);
    if (!reply) {
        delete image;
        return {};
    }
    image->setParent(reply);
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    connect(reply, &QNetworkReply::finished, this, [this, id, reply] {
        emit requestFinished(id, readResponse(*reply).toVariantMap());
    });
    return id;
}

// 为本次请求分配编号并提交数据
QString ApiClient::request(const QString &method, const QString &path, const QVariantMap &query,
                            const QVariant &body, bool requiresAuth)
{
    const QString id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    const QJsonDocument json = QJsonDocument::fromVariant(body);
    auto *reply = !body.isNull() && json.isNull()
        ? nullptr
        : send(method.toLatin1(), path, query, json, requiresAuth);
    // 请求完成后发送编号和结果
    if (reply) {
        connect(reply, &QNetworkReply::finished, this, [this, id, reply] {
            emit requestFinished(id, readResponse(*reply).toVariantMap());
        });
    } else {
        // 异步通知调用方请求创建失败
        QTimer::singleShot(0, this, [this, id] {
            Response response;
            response.errorKind = "request";
            response.message = tr("请求无效：请检查服务地址、接口路径、HTTP 方法和 JSON 请求体");
            emit requestFinished(id, response.toVariantMap());
        });
    }
    return id;
}
