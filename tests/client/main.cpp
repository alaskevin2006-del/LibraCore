#include "../../client/network/ApiClient.h"
#include "../../client/network/BookService.h"
#include <QQmlContext>
#include <QQmlEngine>
#include <QtQuickTest/quicktest.h>
class Setup : public QObject {
  Q_OBJECT
public slots:
  void applicationAvailable() {
    qmlRegisterType<BookService>("LibraCore.Network", 1, 0, "BookService");
    qmlRegisterSingletonInstance("LibraCore.Network", 1, 0, "ApiClient",
                                 &ApiClient::instance());
  }
  void qmlEngineAvailable(QQmlEngine *engine) {
    engine->rootContext()->setContextProperty(
        "testAdminPassword", qEnvironmentVariable("LIBRA_TEST_ADMIN_PASSWORD"));
    engine->rootContext()->setContextProperty(
        "testReaderPassword",
        qEnvironmentVariable("LIBRA_TEST_READER_PASSWORD"));
  }
};
QUICK_TEST_MAIN_WITH_SETUP(libracore, Setup)
#include "main.moc"
