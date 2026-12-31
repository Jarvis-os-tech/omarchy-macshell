#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QString filterText READ filterText WRITE setFilterText NOTIFY filterChanged)
    Q_PROPERTY(QString sortMode READ sortMode WRITE setSortMode NOTIFY filterChanged)
    Q_PROPERTY(bool refreshing READ refreshing NOTIFY stateChanged)
    Q_PROPERTY(bool available READ available NOTIFY stateChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY stateChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY stateChanged)
    Q_PROPERTY(int totalCount READ totalCount NOTIFY windowsChanged)
    Q_PROPERTY(qint64 selfPid READ selfPid CONSTANT)

public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;

    QVariantList windows() const;
    QString filterText() const { return m_filterText; }
    void setFilterText(const QString &text);
    QString sortMode() const { return m_sortMode; }
    void setSortMode(const QString &mode);

    bool refreshing() const { return m_refreshing; }
    bool available() const { return m_available; }
    QString statusMessage() const { return m_statusMessage; }
    QString errorMessage() const { return m_errorMessage; }
    int totalCount() const { return m_allWindows.size(); }
    qint64 selfPid() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void focusWindow(const QString &address);
    Q_INVOKABLE void quitWindow(const QString &address, const QString &title);
    Q_INVOKABLE void forceQuitPid(qint64 pid, const QString &title);
    Q_INVOKABLE void relaunchWindow(const QString &address, qint64 pid, const QString &appClass);
    Q_INVOKABLE void clearMessages();

    // Pure parsing helper exposed for unit tests
    static QVariantList parseClientsJson(const QByteArray &json, qint64 selfPid = -1);

    // Load synthetic windows for tests/screenshots
    void setWindowsForTesting(const QVariantList &list);

signals:
    void windowsChanged();
    void filterChanged();
    void stateChanged();

private:
    static qint64 readProcessRssKb(qint64 pid);
    static QString readProcessExe(qint64 pid);
    void setStatus(const QString &msg);
    void setError(const QString &msg);

    QString m_hyprctl;
    QVariantList m_allWindows;
    QString m_filterText;
    QString m_sortMode = QStringLiteral("name");
    bool m_refreshing = false;
    bool m_available = false;
    QString m_statusMessage;
    QString m_errorMessage;
};
