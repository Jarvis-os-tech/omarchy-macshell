#pragma once

#include <QMap>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class Backend : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY stateChanged)
    Q_PROPERTY(QString statusTitle READ statusTitle NOTIFY stateChanged)
    Q_PROPERTY(QString statusDetail READ statusDetail NOTIFY stateChanged)
    Q_PROPERTY(bool refreshing READ refreshing NOTIFY stateChanged)
    Q_PROPERTY(QVariantList snapshots READ snapshots NOTIFY snapshotsChanged)
    Q_PROPERTY(int selectedIndex READ selectedIndex WRITE setSelectedIndex NOTIFY selectionChanged)
    Q_PROPERTY(QVariantMap selectedSnapshot READ selectedSnapshot NOTIFY selectionChanged)
    Q_PROPERTY(QString bootedSnapshot READ bootedSnapshot NOTIFY stateChanged)
    Q_PROPERTY(QVariantMap storageInfo READ storageInfo NOTIFY storageChanged)
    Q_PROPERTY(QVariantMap tools READ tools NOTIFY toolsChanged)
    Q_PROPERTY(QString diffPreview READ diffPreview NOTIFY diffChanged)
    Q_PROPERTY(QString listCommand READ listCommand CONSTANT)
    Q_PROPERTY(QString createCommand READ createCommand CONSTANT)
    Q_PROPERTY(QString restoreCommand READ restoreCommand NOTIFY selectionChanged)
    Q_PROPERTY(QString bootCommand READ bootCommand NOTIFY selectionChanged)
    Q_PROPERTY(QString toastMessage READ toastMessage NOTIFY toastChanged)

public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;

    QString status() const { return m_status; }
    QString statusTitle() const { return m_statusTitle; }
    QString statusDetail() const { return m_statusDetail; }
    bool refreshing() const { return m_activeProbes > 0; }
    QVariantList snapshots() const { return m_snapshots; }
    int selectedIndex() const { return m_selectedIndex; }
    void setSelectedIndex(int idx);
    QVariantMap selectedSnapshot() const;
    QString bootedSnapshot() const { return m_bootedSnapshot; }
    QVariantMap storageInfo() const { return m_storageInfo; }
    QVariantMap tools() const { return m_tools; }
    QString diffPreview() const { return m_diffPreview; }
    QString listCommand() const { return QStringLiteral("sudo snapper list"); }
    QString createCommand() const { return QStringLiteral("sudo omarchy-snapshot create"); }
    QString restoreCommand() const;
    QString bootCommand() const;
    QString toastMessage() const { return m_toastMessage; }

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void stepNewer();
    Q_INVOKABLE void stepOlder();
    Q_INVOKABLE void copyCommand(const QString &cmd);
    Q_INVOKABLE void clearToast();

    // Pure parsing helpers exposed for unit tests
    static QVariantList parseSnapperCsv(const QString &csv, const QString &bootedId = {});
    static QVariantList parseBtrfsSubvolumes(const QString &output, const QString &bootedId = {});
    static QString parseBootedSnapshot(const QString &cmdline);

    // Load synthetic snapshots for tests/visual previews
    void setSnapshotsForTesting(const QVariantList &list, const QString &status = QStringLiteral("ready"));

signals:
    void stateChanged();
    void snapshotsChanged();
    void selectionChanged();
    void storageChanged();
    void toolsChanged();
    void diffChanged();
    void toastChanged();

private:
    void detectTools();
    void readStorageInfo();
    void probeSnapshots();
    void probeBtrfsFallback();
    void loadBootEntries();
    void loadDiffForSelected();
    void finishProbe();
    void setToast(const QString &msg);

    QString m_status = QStringLiteral("loading");
    QString m_statusTitle;
    QString m_statusDetail;
    int m_activeProbes = 0;
    bool m_permissionDenied = false;
    QVariantList m_snapshots;
    QMap<QString, QString> m_bootEntryTitles;
    int m_selectedIndex = -1;
    QString m_bootedSnapshot;
    QVariantMap m_storageInfo;
    QVariantMap m_tools;
    QString m_diffPreview;
    QString m_toastMessage;
};
