#include "backend.h"

#include <algorithm>
#include <csignal>

#include <QCoreApplication>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>

#include <unistd.h>

Backend::Backend(QObject *parent) : QObject(parent) {
    m_hyprctl = QStandardPaths::findExecutable(QStringLiteral("hyprctl"));
    m_available = !m_hyprctl.isEmpty();
    if (!m_available) {
        m_errorMessage = tr("hyprctl was not found on PATH. Window listing is unavailable.");
    } else if (!qEnvironmentVariableIsSet("OMARCHY_FORCE_QUIT_NO_AUTO_REFRESH")) {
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

qint64 Backend::selfPid() const {
    return QCoreApplication::applicationPid();
}

void Backend::setFilterText(const QString &text) {
    if (m_filterText == text)
        return;
    m_filterText = text;
    emit filterChanged();
    emit windowsChanged();
}

void Backend::setSortMode(const QString &mode) {
    if (m_sortMode == mode)
        return;
    m_sortMode = mode;
    emit filterChanged();
    emit windowsChanged();
}

void Backend::clearMessages() {
    m_statusMessage.clear();
    m_errorMessage.clear();
    emit stateChanged();
}

void Backend::setStatus(const QString &msg) {
    m_errorMessage.clear();
    m_statusMessage = msg;
    emit stateChanged();
}

void Backend::setError(const QString &msg) {
    m_statusMessage.clear();
    m_errorMessage = msg;
    emit stateChanged();
}

qint64 Backend::readProcessRssKb(qint64 pid) {
    if (pid <= 0)
        return 0;
    QFile f(QStringLiteral("/proc/%1/statm").arg(pid));
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return 0;
    const QList<QByteArray> parts = f.readLine().trimmed().split(' ');
    if (parts.size() < 2)
        return 0;
    const qint64 pages = parts[1].toLongLong();
    const long pageSize = ::sysconf(_SC_PAGESIZE);
    return (pageSize > 0) ? (pages * (pageSize / 1024)) : 0;
}

QString Backend::readProcessExe(qint64 pid) {
    if (pid <= 0)
        return {};
    return QFile::symLinkTarget(QStringLiteral("/proc/%1/exe").arg(pid));
}

QVariantList Backend::parseClientsJson(const QByteArray &json, qint64 selfPid) {
    QVariantList result;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isArray())
        return result;

    for (const auto &v : doc.array()) {
        const auto obj = v.toObject();
        if (!obj.value(QStringLiteral("mapped")).toBool(true))
            continue;
        const qint64 pid = obj.value(QStringLiteral("pid")).toInteger();
        const QString title = obj.value(QStringLiteral("title")).toString();
        const QString appClass = obj.value(QStringLiteral("class")).toString();
        const QString initialClass = obj.value(QStringLiteral("initialClass")).toString();
        const QString address = obj.value(QStringLiteral("address")).toString();
        const auto wsObj = obj.value(QStringLiteral("workspace")).toObject();
        const QString wsName = wsObj.value(QStringLiteral("name")).toString();
        const int wsId = wsObj.value(QStringLiteral("id")).toInt();
        const qint64 rssKb = readProcessRssKb(pid);
        const QString exe = readProcessExe(pid);

        QVariantMap item;
        item.insert(QStringLiteral("address"), address);
        item.insert(QStringLiteral("pid"), pid);
        item.insert(QStringLiteral("title"), title.isEmpty() ? appClass : title);
        item.insert(QStringLiteral("appClass"), appClass.isEmpty() ? initialClass : appClass);
        item.insert(QStringLiteral("workspace"), wsName.isEmpty() ? QString::number(wsId) : wsName);
        item.insert(QStringLiteral("workspaceId"), wsId);
        item.insert(QStringLiteral("floating"), obj.value(QStringLiteral("floating")).toBool());
        item.insert(QStringLiteral("xwayland"), obj.value(QStringLiteral("xwayland")).toBool());
        item.insert(QStringLiteral("memoryMb"), QString::number(rssKb / 1024.0, 'f', 1));
        item.insert(QStringLiteral("memoryKb"), rssKb);
        item.insert(QStringLiteral("exe"), exe);
        item.insert(QStringLiteral("isSelf"), selfPid > 0 && pid == selfPid);
        result << item;
    }
    return result;
}

QVariantList Backend::windows() const {
    const QString q = m_filterText.trimmed().toLower();
    QVariantList filtered;
    for (const QVariant &v : m_allWindows) {
        const auto m = v.toMap();
        if (!q.isEmpty()) {
            const bool match = m.value(QStringLiteral("title")).toString().toLower().contains(q)
                || m.value(QStringLiteral("appClass")).toString().toLower().contains(q)
                || m.value(QStringLiteral("workspace")).toString().toLower().contains(q)
                || QString::number(m.value(QStringLiteral("pid")).toLongLong()).contains(q);
            if (!match)
                continue;
        }
        filtered << m;
    }

    std::sort(filtered.begin(), filtered.end(), [this](const QVariant &a, const QVariant &b) {
        const auto ma = a.toMap();
        const auto mb = b.toMap();
        if (m_sortMode == QStringLiteral("memory")) {
            return ma.value(QStringLiteral("memoryKb")).toLongLong() > mb.value(QStringLiteral("memoryKb")).toLongLong();
        }
        if (m_sortMode == QStringLiteral("pid")) {
            return ma.value(QStringLiteral("pid")).toLongLong() < mb.value(QStringLiteral("pid")).toLongLong();
        }
        if (m_sortMode == QStringLiteral("workspace")) {
            return ma.value(QStringLiteral("workspaceId")).toInt() < mb.value(QStringLiteral("workspaceId")).toInt();
        }
        return ma.value(QStringLiteral("title")).toString().compare(mb.value(QStringLiteral("title")).toString(), Qt::CaseInsensitive) < 0;
    });
    return filtered;
}

void Backend::setWindowsForTesting(const QVariantList &list) {
    m_allWindows = list;
    m_available = true;
    emit windowsChanged();
    emit stateChanged();
}

void Backend::refresh() {
    if (m_hyprctl.isEmpty()) {
        m_available = false;
        setError(tr("hyprctl was not found on PATH."));
        return;
    }
    if (m_refreshing)
        return;
    m_refreshing = true;
    emit stateChanged();

    auto *proc = new QProcess(this);
    auto locker = std::make_shared<QEventLoopLocker>();
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), proc,
            [this, proc, locker](int exitCode, QProcess::ExitStatus status) {
                m_refreshing = false;
                if (status == QProcess::NormalExit && exitCode == 0) {
                    m_available = true;
                    m_allWindows = parseClientsJson(proc->readAllStandardOutput(), selfPid());
                    emit windowsChanged();
                    emit stateChanged();
                } else {
                    setError(tr("Could not query Hyprland windows: %1")
                                 .arg(QString::fromUtf8(proc->readAllStandardError()).trimmed()));
                }
                proc->deleteLater();
            });
    connect(proc, &QProcess::errorOccurred, proc, [this, proc, locker](QProcess::ProcessError) {
        m_refreshing = false;
        setError(tr("Failed to run hyprctl: %1").arg(proc->errorString()));
        proc->deleteLater();
    });
    proc->start(m_hyprctl, {QStringLiteral("clients"), QStringLiteral("-j")});
}

void Backend::focusWindow(const QString &address) {
    if (m_hyprctl.isEmpty() || address.isEmpty())
        return;
    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), proc,
            [this, proc](int exitCode, QProcess::ExitStatus status) {
                if (status == QProcess::NormalExit && exitCode == 0) {
                    setStatus(tr("Focused window"));
                } else {
                    setError(tr("Failed to focus window: %1")
                                 .arg(QString::fromUtf8(proc->readAllStandardError()).trimmed()));
                }
                proc->deleteLater();
            });
    proc->start(m_hyprctl, {QStringLiteral("dispatch"), QStringLiteral("focuswindow"), QStringLiteral("address:") + address});
}

void Backend::quitWindow(const QString &address, const QString &title) {
    if (m_hyprctl.isEmpty() || address.isEmpty())
        return;
    auto *proc = new QProcess(this);
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), proc,
            [this, proc, title](int exitCode, QProcess::ExitStatus status) {
                if (status == QProcess::NormalExit && exitCode == 0) {
                    setStatus(tr("Sent close request to %1").arg(title));
                    QTimer::singleShot(350, this, &Backend::refresh);
                } else {
                    setError(tr("Failed to close window: %1")
                                 .arg(QString::fromUtf8(proc->readAllStandardError()).trimmed()));
                }
                proc->deleteLater();
            });
    proc->start(m_hyprctl, {QStringLiteral("dispatch"), QStringLiteral("closewindow"), QStringLiteral("address:") + address});
}

void Backend::forceQuitPid(qint64 pid, const QString &title) {
    if (pid <= 1) {
        setError(tr("Refusing to terminate protected system PID %1.").arg(pid));
        return;
    }
    if (pid == selfPid()) {
        setError(tr("Cannot Force Quit this Force Quit window."));
        return;
    }
    if (::kill(static_cast<pid_t>(pid), SIGKILL) == 0) {
        setStatus(tr("Force quit %1 (PID %2)").arg(title).arg(pid));
        QTimer::singleShot(300, this, &Backend::refresh);
    } else {
        setError(tr("Could not send SIGKILL to PID %1.").arg(pid));
    }
}

void Backend::relaunchWindow(const QString &address, qint64 pid, const QString &appClass) {
    QString exe = readProcessExe(pid);
    if (exe.isEmpty() && !appClass.isEmpty())
        exe = QStandardPaths::findExecutable(appClass);
    if (exe.isEmpty() || !QFileInfo::exists(exe)) {
        setError(tr("Cannot locate executable to relaunch %1.").arg(appClass));
        return;
    }
    // Focus first or close gently, then start a detached copy.
    if (!QProcess::startDetached(exe, {})) {
        setError(tr("Failed to relaunch %1.").arg(appClass));
        return;
    }
    if (!address.isEmpty()) {
        setStatus(tr("Relaunched %1").arg(appClass));
        QTimer::singleShot(400, this, &Backend::refresh);
    }
}
