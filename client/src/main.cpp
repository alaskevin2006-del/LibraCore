#include "../network/ApiClient.h"
#include "../network/BookService.h"
#include <QGuiApplication>
#include <QQmlApplicationEngine>

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);

    // 注册可供 QML 创建的图书查询服务
    qmlRegisterType<BookService>("LibraCore.Network", 1, 0, "BookService");
    // 注册全局共享的网络客户端
    qmlRegisterSingletonInstance("LibraCore.Network", 1, 0, "ApiClient", &ApiClient::instance());
    QQmlApplicationEngine engine;
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    // 加载应用主窗口
    engine.loadFromModule("client", "Main");

    return QGuiApplication::exec();
}
