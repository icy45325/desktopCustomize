#include "appsettings.h"
#include "calendarstore.h"
#include "chatstore.h"
#include "mockserver.h"
#include "notifier.h"
#include "selftest.h"
#include "windowmanager.h"

#include <QApplication>
#include <QDir>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QTimer>

// --smoke：打包后的冒烟测试。加载界面、切到日历模块，期间出现任何 QML 报错（缺模块 / 缺插件等）就以 1 退出，否则 0。
static int g_qmlErrors = 0;
static QtMessageHandler g_prevHandler = nullptr;
static void smokeHandler(QtMsgType type, const QMessageLogContext &ctx, const QString &msg)
{
    if (type >= QtWarningMsg && (msg.contains(QLatin1String("qrc:")) || msg.contains(QLatin1String(".qml"))
                                 || msg.contains(QLatin1String("module")) || msg.contains(QLatin1String("plugin"))))
        ++g_qmlErrors;
    if (g_prevHandler) g_prevHandler(type, ctx, msg);
}

int main(int argc, char *argv[])
{
    // 用 QApplication 而不是 QGuiApplication：QSystemTrayIcon 属于 QtWidgets。
    QApplication app(argc, argv);
    const bool smoke = app.arguments().contains(QStringLiteral("--smoke"));
    if (smoke) {
        g_prevHandler = qInstallMessageHandler(smokeHandler);
        qputenv("CHATDEMO_DATA_DIR", QDir::tempPath().toUtf8() + "/chatdemo-smoke-" + QByteArray::number(QCoreApplication::applicationPid()));
    }
    // 自测断言基于中文示例数据：没指定语言时固定用中文（--selftest --calendar 里另有英文切换的用例）
    if (app.arguments().contains(QStringLiteral("--selftest")) && !qEnvironmentVariableIsSet("CHATDEMO_LANG"))
        qputenv("CHATDEMO_LANG", "zh");
    QApplication::setApplicationName(QStringLiteral("ChatDemo"));
    QApplication::setOrganizationName(QStringLiteral("ChatDemo"));
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    // 单进程、单个 QQmlEngine；所有窗口共享同一组 C++ 单例 Store。
    QQmlApplicationEngine engine;
    engine.addImportPath(QStringLiteral("qrc:/qt/qml"));
    WindowManager::instance()->setEngine(&engine);
    AppSettings::instance()->install(&engine);   // 装上界面语言的翻译（中文为源文本，英文加载 .qm）

    Notifier notifier;
    QObject::connect(ChatStore::instance(), &ChatStore::notificationRequested, &notifier, &Notifier::notify);
    QObject::connect(CalendarStore::instance(), &CalendarStore::notificationRequested, &notifier, &Notifier::notify);
    QObject::connect(&notifier, &Notifier::clicked, WindowManager::instance(), &WindowManager::route);
    // placement 变化时刷新会话列表里的「已拆出」标记
    // （WindowManager::setPlacement 已直接通知 ChatStore）

    MockServer mock;
    mock.start();

    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app,
                     [] { QCoreApplication::exit(-1); }, Qt::QueuedConnection);
    engine.load(QUrl(QStringLiteral("qrc:/qt/qml/ChatDemo/qml/Main.qml")));

    if (smoke) {
        QTimer::singleShot(1200, [] { WindowManager::instance()->setModule(QStringLiteral("calendar")); });
        QTimer::singleShot(2600, [&engine] {
            const bool ok = !engine.rootObjects().isEmpty() && g_qmlErrors == 0;
            qInfo("SMOKE %s (%d QML errors)", ok ? "OK" : "FAILED", g_qmlErrors);
            WindowManager::instance()->setModule(QStringLiteral("chat"));
            QCoreApplication::exit(ok ? 0 : 1);
        });
    }

    const QStringList args = app.arguments();
    if (args.contains(QStringLiteral("--selftest")))
        SelfTest::schedule(args.contains(QStringLiteral("--perf")) ? 4 : args.contains(QStringLiteral("--calendar")) ? 3 : args.contains(QStringLiteral("--phase2")) ? 2 : 1);

    return app.exec();
}
