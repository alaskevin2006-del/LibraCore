#pragma once
#include <QObject>
#include <QPointer>
#include <QNetworkReply>
#include <QVariantList>

// One instance per consumer; starting a query supersedes its previous request.
class BookService : public QObject {
    Q_OBJECT
    // 向页面提供加载状态和错误信息
    Q_PROPERTY(bool loading READ loading NOTIFY stateChanged)
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
public:
    explicit BookService(QObject *parent = nullptr) : QObject(parent) {}
    ~BookService() override;
    bool loading() const { return busy; }
    QString error() const { return message; }
    // 提供分页搜索接口
    Q_INVOKABLE void search(const QString &keyword, int page = 1, int pageSize = 20, const QString &category = QString());
signals:
    void stateChanged();
    // 向页面发送搜索结果
    void booksReceived(const QVariantList &books, const QVariantMap &meta);
// 保存搜索状态和当前网络请求
private:
    void cancelSearch();

    QPointer<QNetworkReply> active;
    bool busy = false;
    QString message;
};
