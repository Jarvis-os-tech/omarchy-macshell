#include "backend.h"

#include <QClipboard>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTimer>

namespace {

QString findTool(const QString &name) {
    const QString found = QStandardPaths::findExecutable(name);
    if (!found.isEmpty())
        return found;
    const QString omarchyPath = QStringLiteral("/usr/share/omarchy/bin/") + name;
    if (QFile::exists(omarchyPath))
        return omarchyPath;
    return {};
}

QString readText(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    return QString::fromUtf8(f.readAll());
}

} // namespace

Backend::Backend(QObject *parent) : QObject(parent) {
    detectTools();
    readStorageInfo();
    m_bootedSnapshot = parseBootedSnapshot(readText(QStringLiteral("/proc/cmdline")));
    if (!qEnvironmentVariableIsSet("OMARCHY_TIMEMACHINE_NO_AUTO_REFRESH")) {
        QTimer::singleShot(0, this, &Backend::refresh);
    }
}

Backend::~Backend() {
    for (QProcess *proc : findChildren<QProcess *>()) {
        proc->disconnect();
        if (proc->state() != QProcess::NotRunning) {
            proc->kill();
            proc->waitForFinished(500);
        }
    }
}

void Backend::detectTools() {
    QVariantMap map;
    map.insert(QStringLiteral("snapper"), !findTool(QStringLiteral("snapper")).isEmpty());
    map.insert(QStringLiteral("btrfs"), !findTool(QStringLiteral("btrfs")).isEmpty());
    map.insert(QStringLiteral("omarchy-snapshot"), !findTool(QStringLiteral("omarchy-snapshot")).isEmpty());
    map.insert(QStringLiteral("snapshotsDirReadable"), QFileInfo(QStringLiteral("/.snapshots")).isReadable());
    map.insert(QStringLiteral("bootStoreReadable"), QFileInfo(QStringLiteral("/var/lib/omarchy/boot/entries")).isReadable());
    m_tools = map;
    emit toolsChanged();
}

void Backend::readStorageInfo() {
    QVariantMap info;
    const QStorageInfo root = QStorageInfo::root();
    if (root.isValid()) {
        const qint64 total = root.bytesTotal();
        const qint64 avail = root.bytesAvailable();
        const qint64 used = qMax<qint64>(0, total - avail);
        info.insert(QStringLiteral("mount"), root.rootPath());
        info.insert(QStringLiteral("device"), QString::fromLatin1(root.device()));
        info.insert(QStringLiteral("fsType"), QString::fromLatin1(root.fileSystemType()));
        info.insert(QStringLiteral("totalGb"), QString::number(total / (1024.0 * 1024.0 * 1024.0), 'f', 1));
        info.insert(QStringLiteral("usedGb"), QString::number(used / (1024.0 * 1024.0 * 1024.0), 'f', 1));
        info.insert(QStringLiteral("freeGb"), QString::number(avail / (1024.0 * 1024.0 * 1024.0), 'f', 1));
        info.insert(QStringLiteral("usedRatio"), total > 0 ? double(used) / double(total) : 0.0);
    }
    m_storageInfo = info;
    emit storageChanged();
}

QString Backend::parseBootedSnapshot(const QString &cmdline) {
    static const QRegularExpression re(QStringLiteral(R"(subvol=[^ ,]*/\.snapshots/(\d+)/snapshot)"));
    if (const auto m = re.match(cmdline); m.hasMatch())
        return m.captured(1);
    return {};
}

QVariantList Backend::parseSnapperCsv(const QString &csv, const QString &bootedId) {
    QVariantList result;
    const QStringList lines = csv.split('\n', Qt::SkipEmptyParts);
    if (lines.size() < 2)
        return result;

    // Header: config,subvolume,number,default,active,type,pre-number,date,user,used-space,cleanup,description,userdata
    const QStringList headers = lines[0].trimmed().split(',');
    auto colIndex = [&headers](const QString &name) { return headers.indexOf(name); };

    const int iNum = colIndex(QStringLiteral("number"));
    const int iType = colIndex(QStringLiteral("type"));
    const int iPre = colIndex(QStringLiteral("pre-number"));
    const int iDate = colIndex(QStringLiteral("date"));
    const int iUser = colIndex(QStringLiteral("user"));
    const int iUsed = colIndex(QStringLiteral("used-space"));
    const int iCleanup = colIndex(QStringLiteral("cleanup"));
    const int iDesc = colIndex(QStringLiteral("description"));
    const int iSubvol = colIndex(QStringLiteral("subvolume"));

    for (int i = lines.size() - 1; i >= 1; --i) {
        const QStringList fields = lines[i].trimmed().split(',');
        if (fields.size() <= qMax(iNum, 2))
            continue;
        const QString num = (iNum >= 0 && iNum < fields.size()) ? fields[iNum].trimmed() : QString();
        if (num == QStringLiteral("0") || num.isEmpty())
            continue;

        QVariantMap item;
        item.insert(QStringLiteral("id"), num);
        item.insert(QStringLiteral("type"), (iType >= 0 && iType < fields.size()) ? fields[iType].trimmed() : QStringLiteral("single"));
        item.insert(QStringLiteral("preNumber"), (iPre >= 0 && iPre < fields.size()) ? fields[iPre].trimmed() : QString());
        item.insert(QStringLiteral("date"), (iDate >= 0 && iDate < fields.size()) ? fields[iDate].trimmed() : QStringLiteral("Unknown date"));
        item.insert(QStringLiteral("user"), (iUser >= 0 && iUser < fields.size()) ? fields[iUser].trimmed() : QStringLiteral("root"));
        item.insert(QStringLiteral("usedSpace"), (iUsed >= 0 && iUsed < fields.size()) ? fields[iUsed].trimmed() : QStringLiteral("—"));
        item.insert(QStringLiteral("cleanup"), (iCleanup >= 0 && iCleanup < fields.size()) ? fields[iCleanup].trimmed() : QString());
        const QString desc = (iDesc >= 0 && iDesc < fields.size()) ? fields[iDesc].trimmed() : QString();
        item.insert(QStringLiteral("description"), desc.isEmpty() ? tr("System Snapshot #%1").arg(num) : desc);
        item.insert(QStringLiteral("subvolume"), (iSubvol >= 0 && iSubvol < fields.size()) ? fields[iSubvol].trimmed() : QStringLiteral("/"));
        item.insert(QStringLiteral("source"), QStringLiteral("snapper"));
        item.insert(QStringLiteral("isBooted"), !bootedId.isEmpty() && bootedId == num);
        result << item;
    }
    return result;
}

QVariantList Backend::parseBtrfsSubvolumes(const QString &output, const QString &bootedId) {
    QVariantList result;
    static const QRegularExpression re(QStringLiteral(R"(path\s+(.+\.snapshots/(\d+)/snapshot)\s*$)"));
    for (const QString &raw : output.split('\n', Qt::SkipEmptyParts)) {
        if (const auto m = re.match(raw.trimmed()); m.hasMatch()) {
            const QString num = m.captured(2);
            QVariantMap item;
            item.insert(QStringLiteral("id"), num);
            item.insert(QStringLiteral("type"), QStringLiteral("btrfs"));
            item.insert(QStringLiteral("preNumber"), QString());
            item.insert(QStringLiteral("date"), QStringLiteral("Snapshot subvolume"));
            item.insert(QStringLiteral("user"), QStringLiteral("root"));
            item.insert(QStringLiteral("usedSpace"), QStringLiteral("—"));
            item.insert(QStringLiteral("cleanup"), QString());
            item.insert(QStringLiteral("description"), m.captured(1));
            item.insert(QStringLiteral("subvolume"), m.captured(1));
            item.insert(QStringLiteral("source"), QStringLiteral("btrfs"));
            item.insert(QStringLiteral("isBooted"), !bootedId.isEmpty() && bootedId == num);
            result << item;
        }
    }
    return result;
}

QVariantMap Backend::selectedSnapshot() const {
    if (m_selectedIndex >= 0 && m_selectedIndex < m_snapshots.size())
        return m_snapshots[m_selectedIndex].toMap();
    return {};
}

void Backend::setSelectedIndex(int idx) {
    if (m_snapshots.isEmpty()) {
        if (m_selectedIndex != -1) {
            m_selectedIndex = -1;
            emit selectionChanged();
            m_diffPreview.clear();
            emit diffChanged();
        }
        return;
    }
    const int clamped = qBound(0, idx, m_snapshots.size() - 1);
    if (m_selectedIndex == clamped)
        return;
    m_selectedIndex = clamped;
    emit selectionChanged();
    loadDiffForSelected();
}

void Backend::stepNewer() {
    if (!m_snapshots.isEmpty())
        setSelectedIndex(qMax(0, m_selectedIndex - 1));
}

void Backend::stepOlder() {
    if (!m_snapshots.isEmpty())
        setSelectedIndex(qMin(m_snapshots.size() - 1, m_selectedIndex + 1));
}

QString Backend::restoreCommand() const {
    const auto s = selectedSnapshot();
    const QString id = s.value(QStringLiteral("id")).toString();
    if (id.isEmpty())
        return QStringLiteral("sudo omarchy-snapshot restore <NUMBER>");
    return QStringLiteral("sudo omarchy-snapshot restore %1").arg(id);
}

QString Backend::bootCommand() const {
    const auto s = selectedSnapshot();
    const QString id = s.value(QStringLiteral("id")).toString();
    if (id.isEmpty())
        return QStringLiteral("sudo omarchy-snapshot boot <NUMBER>");
    return QStringLiteral("sudo omarchy-snapshot boot %1").arg(id);
}

void Backend::setToast(const QString &msg) {
    m_toastMessage = msg;
    emit toastChanged();
}

void Backend::clearToast() {
    m_toastMessage.clear();
    emit toastChanged();
}

void Backend::copyCommand(const QString &cmd) {
    if (auto *clip = QGuiApplication::clipboard()) {
        clip->setText(cmd);
        setToast(tr("Copied command to clipboard"));
    }
}

void Backend::setSnapshotsForTesting(const QVariantList &list, const QString &status) {
    m_snapshots = list;
    m_status = status;
    m_selectedIndex = list.isEmpty() ? -1 : 0;
    if (status == QStringLiteral("ready")) {
        m_statusTitle = tr("Snapshots ready");
        m_statusDetail = tr("Showing %n snapshot(s).", "", list.size());
    }
    emit snapshotsChanged();
    emit selectionChanged();
    emit stateChanged();
}

void Backend::loadBootEntries() {
    m_bootEntryTitles.clear();
    const QString content = readText(QStringLiteral("/var/lib/omarchy/boot/entries"));
    if (content.isEmpty())
        return;
    for (const QString &line : content.split('\n', Qt::SkipEmptyParts)) {
        const QStringList parts = line.split('\t');
        if (parts.size() >= 3 && parts[0].startsWith(QStringLiteral("snapshot-"))) {
            const QString num = parts[0].mid(QStringLiteral("snapshot-").size());
            m_bootEntryTitles.insert(num, parts[2].trimmed());
        }
    }
}

void Backend::refresh() {
    detectTools();
    readStorageInfo();
    loadBootEntries();
    m_permissionDenied = false;
    m_snapshots.clear();
    m_diffPreview.clear();
    emit snapshotsChanged();
    emit diffChanged();

    m_status = QStringLiteral("loading");
    m_statusTitle = tr("Checking snapshots…");
    m_statusDetail.clear();
    emit stateChanged();

    probeSnapshots();
}

void Backend::probeSnapshots() {
    const QString snapper = findTool(QStringLiteral("snapper"));
    if (snapper.isEmpty()) {
        probeBtrfsFallback();
        return;
    }

    ++m_activeProbes;
    auto *proc = new QProcess(this);
    auto locker = std::make_shared<QEventLoopLocker>();
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this, proc, locker](int exitCode, QProcess::ExitStatus status) {
                const QString out = QString::fromUtf8(proc->readAllStandardOutput());
                const QString err = QString::fromUtf8(proc->readAllStandardError()).trimmed();
                if (status == QProcess::NormalExit && exitCode == 0) {
                    m_snapshots = parseSnapperCsv(out, m_bootedSnapshot);
                    emit snapshotsChanged();
                    finishProbe();
                } else {
                    if (err.contains(QStringLiteral("No permissions"), Qt::CaseInsensitive)
                        || err.contains(QStringLiteral("Permission denied"), Qt::CaseInsensitive)
                        || err.contains(QStringLiteral("not permitted"), Qt::CaseInsensitive)) {
                        m_permissionDenied = true;
                    }
                    probeBtrfsFallback();
                }
                --m_activeProbes;
                emit stateChanged();
                proc->deleteLater();
            });
    connect(proc, &QProcess::errorOccurred, this, [this, proc, locker](QProcess::ProcessError) {
        --m_activeProbes;
        probeBtrfsFallback();
        emit stateChanged();
        proc->deleteLater();
    });
    proc->start(snapper, {QStringLiteral("--csvout"), QStringLiteral("list")});
}

void Backend::probeBtrfsFallback() {
    const QString btrfs = findTool(QStringLiteral("btrfs"));
    if (btrfs.isEmpty()) {
        finishProbe();
        return;
    }

    ++m_activeProbes;
    auto *proc = new QProcess(this);
    auto locker = std::make_shared<QEventLoopLocker>();
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this, proc, locker](int exitCode, QProcess::ExitStatus status) {
                const QString out = QString::fromUtf8(proc->readAllStandardOutput());
                const QString err = QString::fromUtf8(proc->readAllStandardError()).trimmed();
                if (status == QProcess::NormalExit && exitCode == 0) {
                    m_snapshots = parseBtrfsSubvolumes(out, m_bootedSnapshot);
                    emit snapshotsChanged();
                } else if (err.contains(QStringLiteral("not permitted"), Qt::CaseInsensitive)
                           || err.contains(QStringLiteral("Permission denied"), Qt::CaseInsensitive)) {
                    m_permissionDenied = true;
                }
                --m_activeProbes;
                finishProbe();
                proc->deleteLater();
            });
    connect(proc, &QProcess::errorOccurred, this, [this, proc, locker](QProcess::ProcessError) {
        --m_activeProbes;
        finishProbe();
        proc->deleteLater();
    });
    proc->start(btrfs, {QStringLiteral("subvolume"), QStringLiteral("list"), QStringLiteral("/")});
}

void Backend::finishProbe() {
    // Also populate from readable Omarchy boot entries if snapper/btrfs required root
    if (m_snapshots.isEmpty() && !m_bootEntryTitles.isEmpty()) {
        for (auto it = m_bootEntryTitles.constBegin(); it != m_bootEntryTitles.constEnd(); ++it) {
            QVariantMap item;
            item.insert(QStringLiteral("id"), it.key());
            item.insert(QStringLiteral("type"), QStringLiteral("boot-entry"));
            item.insert(QStringLiteral("preNumber"), QString());
            item.insert(QStringLiteral("date"), QStringLiteral("Bootable snapshot"));
            item.insert(QStringLiteral("user"), QStringLiteral("root"));
            item.insert(QStringLiteral("usedSpace"), QStringLiteral("—"));
            item.insert(QStringLiteral("cleanup"), QString());
            item.insert(QStringLiteral("description"), it.value());
            item.insert(QStringLiteral("subvolume"), QStringLiteral("/"));
            item.insert(QStringLiteral("source"), QStringLiteral("boot-store"));
            item.insert(QStringLiteral("isBooted"), !m_bootedSnapshot.isEmpty() && m_bootedSnapshot == it.key());
            m_snapshots.prepend(item);
        }
        emit snapshotsChanged();
    }

    if (!m_snapshots.isEmpty()) {
        m_status = QStringLiteral("ready");
        m_statusTitle = tr("Read-only snapshot archive ready");
        m_statusDetail = tr("Showing %n snapshot(s). Restore commands are previewed safely for your terminal.", "", m_snapshots.size());
        m_selectedIndex = 0;
        emit selectionChanged();
        loadDiffForSelected();
    } else if (m_permissionDenied) {
        m_status = QStringLiteral("permission_required");
        m_statusTitle = tr("Administrator permission required to list snapshots");
        m_statusDetail = tr("Time Machine never runs sudo silently or bypasses permissions. Run \"sudo snapper list\" in a terminal or configure read access for your user to browse live snapshots here.");
        m_selectedIndex = -1;
        emit selectionChanged();
    } else if (!m_tools.value(QStringLiteral("snapper")).toBool() && !m_tools.value(QStringLiteral("btrfs")).toBool()) {
        m_status = QStringLiteral("unavailable");
        m_statusTitle = tr("Snapshot tools unavailable");
        m_statusDetail = tr("Neither snapper nor btrfs-progs was found on PATH.");
        m_selectedIndex = -1;
        emit selectionChanged();
    } else {
        m_status = QStringLiteral("empty");
        m_statusTitle = tr("No snapshots found");
        m_statusDetail = tr("No Btrfs or Snapper snapshots are currently recorded. Use the command below to create one.");
        m_selectedIndex = -1;
        emit selectionChanged();
    }
    emit stateChanged();
}

void Backend::loadDiffForSelected() {
    const auto s = selectedSnapshot();
    const QString id = s.value(QStringLiteral("id")).toString();
    const QString pre = s.value(QStringLiteral("preNumber")).toString();
    if (id.isEmpty() || s.value(QStringLiteral("source")).toString() != QStringLiteral("snapper")) {
        m_diffPreview = tr("No live diff available for this entry. Inspect changes safely in a terminal with:\nsudo snapper status %1..0").arg(id.isEmpty() ? QStringLiteral("<N>") : id);
        emit diffChanged();
        return;
    }

    const QString range = pre.isEmpty() ? (id + QStringLiteral("..0")) : (pre + QStringLiteral("..") + id);
    const QString snapper = findTool(QStringLiteral("snapper"));
    if (snapper.isEmpty())
        return;

    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [this, proc, range](int exitCode, QProcess::ExitStatus status) {
                if (status == QProcess::NormalExit && exitCode == 0) {
                    const QString out = QString::fromUtf8(proc->readAllStandardOutput()).trimmed();
                    m_diffPreview = out.isEmpty() ? tr("No file differences reported for %1.").arg(range) : out.left(8000);
                } else {
                    m_diffPreview = tr("Diff unavailable without administrator privileges.\nRun: sudo snapper status %1").arg(range);
                }
                emit diffChanged();
                proc->deleteLater();
            });
    proc->start(snapper, {QStringLiteral("status"), range});
}
