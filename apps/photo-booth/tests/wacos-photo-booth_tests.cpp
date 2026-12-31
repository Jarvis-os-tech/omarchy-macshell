#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QtTest>

#include "backend.h"
#include "previewprovider.h"
#include "theme.h"
#include "translator.h"

namespace {

QQuickItem *item(QQuickItem *from, const QString &name) {
    for (auto *child : from->childItems()) {
        if (child->objectName() == name)
            return child;
        if (auto *found = item(child, name))
            return found;
    }
    return nullptr;
}

QJsonObject readCatalog(const QString &path) {
    QFile file(path);
    return file.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(file.readAll()).object() : QJsonObject();
}

QStringList placeholders(const QString &text) {
    static const QRegularExpression placeholder("%L?(?:[1-9][0-9]?|n)");
    QStringList found;
    for (auto it = placeholder.globalMatch(text); it.hasNext();)
        found << it.next().captured();
    found.sort();
    return found;
}

QMap<QString, bool> translatables(const QString &folder, QStringList *problems) {
    QMap<QString, bool> found;
    for (const QFileInfo &info : QDir(folder).entryInfoList({"*.qml", "*.js", "*.cpp", "*.h"}, QDir::Files)) {
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString code = QString::fromUtf8(file.readAll());
        qsizetype i = 0;
        auto literal = [&](QString *text) {
            const QChar quote = code[i++];
            for (; i < code.size() && code[i] != quote; ++i) {
                if (code[i] == '\\' && i + 1 < code.size()) {
                    const QChar escaped = code[++i];
                    const int digits = escaped == 'u' ? 4 : escaped == 'x' ? 2 : 0;
                    bool hex = false;
                    const ushort unit = code.mid(i + 1, digits).toUShort(&hex, 16);
                    if (digits && hex) {
                        *text += QChar(unit);
                        i += digits;
                    } else {
                        *text += escaped == 'n' ? QChar('\n') : escaped == 't' ? QChar('\t') : escaped;
                    }
                } else {
                    *text += code[i];
                }
            }
            ++i;
        };
        auto skipSpace = [&] {
            while (i < code.size() && code[i].isSpace())
                ++i;
        };
        while (i < code.size()) {
            const QChar c = code[i];
            if (code.mid(i, 2) == "//") {
                i = code.indexOf('\n', i);
                if (i < 0)
                    break;
            } else if (code.mid(i, 2) == "/*") {
                i = code.indexOf("*/", i + 2);
                if (i < 0)
                    break;
                i += 2;
            } else if (c == '"' || c == '\'') {
                QString skipped;
                literal(&skipped);
            } else if (c.isLetter() || c == '_') {
                const qsizetype start = i;
                while (i < code.size() && (code[i].isLetterOrNumber() || code[i] == '_'))
                    ++i;
                const QString word = code.mid(start, i - start);
                skipSpace();
                if ((word != "qsTr" && word != "tr") || i >= code.size() || code[i] != '(')
                    continue;
                ++i;
                skipSpace();
                if (i >= code.size() || (code[i] != '"' && code[i] != '\'')) {
                    *problems << info.fileName() + ": not a literal: " + code.mid(start, 40);
                    continue;
                }
                QString text;
                do {
                    literal(&text);
                    skipSpace();
                } while (i < code.size() && code[i] == '"');
                int depth = 0, commas = 0;
                while (i < code.size()) {
                    const QChar d = code[i];
                    if (d == '"' || d == '\'') {
                        QString skipped;
                        literal(&skipped);
                        continue;
                    }
                    if (d == '(' || d == '[' || d == '{')
                        ++depth;
                    else if ((d == ')' || d == ']' || d == '}') && depth-- == 0)
                        break;
                    else if (d == ',' && depth == 0)
                        ++commas;
                    ++i;
                }
                found[text] = found.value(text) || commas >= 2;
            } else {
                ++i;
            }
        }
    }
    return found;
}

} // namespace

class PhotoBoothTests : public QObject {
    Q_OBJECT

private slots:
    void initTestCase() { QQuickStyle::setStyle("Material"); }

    void filtersTransformPixelsDistinctly() {
        const QImage base = Backend::generateStudioSample(QSize(120, 80));
        QCOMPARE(Backend::applyFilter(base, 0).size(), base.size());
        const QImage mono = Backend::applyFilter(base, 1);
        const QImage sepia = Backend::applyFilter(base, 2);
        const QImage vivid = Backend::applyFilter(base, 3);
        const QImage cool = Backend::applyFilter(base, 4);
        const QImage vintage = Backend::applyFilter(base, 5);
        QVERIFY(mono != base);
        QVERIFY(sepia != mono);
        QVERIFY(vivid != base);
        QVERIFY(cool != sepia);
        QVERIFY(vintage != base);
        // Mono pixel has equal RGB channels.
        const QRgb p = mono.pixel(20, 20);
        QCOMPARE(qRed(p), qGreen(p));
        QCOMPARE(qGreen(p), qBlue(p));
    }

    void capturesPersistsSelectsAndDeletesPhotos() {
        QTemporaryDir dir;
        Backend backend(dir.path(), true);
        QCOMPARE(backend.libraryItems().size(), 0);
        QVERIFY(backend.testPreviewMode());
        QVERIFY(!backend.liveCameraEnabled());

        backend.setActiveFilter(2); // Sepia
        QVERIFY(backend.captureTestFrame());
        QCOMPARE(backend.libraryItems().size(), 1);
        const QString savedPath = backend.libraryItems().first().toMap().value("path").toString();
        QVERIFY(QFileInfo::exists(savedPath));

        backend.selectItem(0);
        QVERIFY(backend.viewingSavedItem());
        backend.backToCamera();
        QVERIFY(!backend.viewingSavedItem());

        QVERIFY(backend.deleteItem(savedPath));
        QCOMPARE(backend.libraryItems().size(), 0);
    }

    void importsPhotoIntoPreview() {
        QTemporaryDir dir;
        const QString srcImg = dir.filePath("sample.png");
        QVERIFY(Backend::generateStudioSample(QSize(320, 240)).save(srcImg, "PNG"));

        Backend backend(dir.filePath("library"), true);
        QVERIFY(backend.importPhotoFile(srcImg));
        QVERIFY(backend.testPreviewMode());
        QVERIFY(backend.captureTestFrame());
        QCOMPARE(backend.libraryItems().size(), 1);
    }

    void videoModeWithoutCameraShowsGracefulError() {
        QTemporaryDir dir;
        Backend backend(dir.path(), true);
        backend.setCaptureMode(1);
        backend.triggerShutter();
        QVERIFY(backend.statusIsError());
        QVERIFY(!backend.isRecording());
    }

    void englishCatalogListsEveryString() {
        const QString sources = QFileInfo(QFINDTESTDATA("../src/Main.qml")).absolutePath();
        QStringList problems;
        const QMap<QString, bool> used = translatables(sources, &problems);
        const QJsonObject english = readCatalog(sources + "/i18n/en.json");
        for (auto it = used.begin(); it != used.end(); ++it) {
            const QJsonValue value = english.value(it.key());
            if (value.isUndefined())
                problems << "missing from en.json: " + it.key();
            else if (it.value() && (value.toObject().keys() != QStringList{"one", "other"}
                                    || value.toObject().value("other").toString() != it.key()))
                problems << "counted, so needs its one and other forms: " + it.key();
            else if (!it.value() && value.toString() != it.key())
                problems << "should be itself: " + it.key();
        }
        for (const QString &key : english.keys())
            if (!used.contains(key))
                problems << "in en.json but no source translates it: " + key;
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void catalogsMatchTheEnglishOne() {
        const QString folder = QFileInfo(QFINDTESTDATA("../src/i18n/en.json")).absolutePath();
        const QJsonObject english = readCatalog(folder + "/en.json");
        QStringList problems;
        for (const QFileInfo &file : QDir(folder).entryInfoList({"*.json"}, QDir::Files)) {
            const QString code = file.completeBaseName();
            const QJsonObject catalog = readCatalog(file.filePath());
            if (catalog.isEmpty())
                problems << code + ": not a JSON object, or empty";
            QSet<QString> categories{"other", Translator::pluralCategory(code, 1000000)};
            for (long long n = 0; n <= 1000; ++n)
                categories << Translator::pluralCategory(code, n);
            for (auto it = catalog.begin(); it != catalog.end(); ++it) {
                const QString where = code + ": " + it.key() + ": ";
                const QJsonValue source = english.value(it.key());
                if (source.isUndefined()) {
                    problems << where + "not in en.json";
                } else if (source.isString()) {
                    if (!it.value().isString() || it.value().toString().isEmpty())
                        problems << where + "needs a translation";
                    else if (placeholders(it.value().toString()) != placeholders(it.key()))
                        problems << where + "has other placeholders than the English";
                }
            }
        }
        QVERIFY2(problems.isEmpty(), qPrintable(problems.join('\n')));
    }

    void windowLoadsWithoutCameraAndAnswersKeyboard() {
        QTemporaryDir dir;
        Translator translator(dir.path() + "/language");
        QCoreApplication::installTranslator(&translator);
        Theme theme(dir.path());
        Backend backend(dir.path(), true);

        QQmlApplicationEngine engine;
        engine.addImageProvider(QStringLiteral("booth"), new PreviewProvider(&backend));
        QStringList warnings;
        connect(&engine, &QQmlEngine::warnings, this, [&](const QList<QQmlError> &errors) {
            for (const auto &error : errors)
                warnings << error.toString();
        });
        engine.rootContext()->setContextProperty("translator", &translator);
        engine.rootContext()->setContextProperty("theme", &theme);
        engine.rootContext()->setContextProperty("backend", &backend);
        engine.load(QUrl("qrc:/Main.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        window->requestActivate();
        QVERIFY(QTest::qWaitForWindowActive(window));

        // Toggle Effects strip with E.
        auto *strip = item(window->contentItem(), "filterStrip");
        QVERIFY(strip);
        QVERIFY(strip->isVisible());
        QTest::keyClick(window, 'E');
        QVERIFY(!strip->isVisible());
        QTest::keyClick(window, 'E');
        QVERIFY(strip->isVisible());

        // Toggle mirror with M.
        const bool initialMirror = backend.mirror();
        QTest::keyClick(window, 'M');
        QCOMPARE(backend.mirror(), !initialMirror);

        // Switch mode with 2 / 1.
        QTest::keyClick(window, '2');
        QCOMPARE(backend.captureMode(), 1);
        QTest::keyClick(window, '1');
        QCOMPARE(backend.captureMode(), 0);

        // Instant capture with countdown off + Space.
        backend.setCountdownEnabled(false);
        QTest::keyClick(window, Qt::Key_Space);
        QTRY_COMPARE(backend.libraryItems().size(), 1);

        // Shortcuts overlay with ? and Escape.
        auto *help = window->findChild<QObject *>("help");
        QVERIFY(help);
        QTest::keyClick(window, '?');
        QTRY_VERIFY(help->property("opened").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!help->property("visible").toBool());

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        QCoreApplication::removeTranslator(&translator);
    }
};

QTEST_MAIN(PhotoBoothTests)
#include "wacos-photo-booth_tests.moc"
