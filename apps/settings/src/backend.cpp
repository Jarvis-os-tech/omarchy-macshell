#include "backend.h"

#include <QDir>
#include <QEventLoopLocker>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QSysInfo>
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

QString readTextFile(const QString &path) {
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};
    return QString::fromUtf8(f.readAll()).trimmed();
}

QString modMaskToString(int mask) {
    QStringList parts;
    if (mask & 64) parts << QStringLiteral("Super");
    if (mask & 4)  parts << QStringLiteral("Ctrl");
    if (mask & 8)  parts << QStringLiteral("Alt");
    if (mask & 1)  parts << QStringLiteral("Shift");
    return parts.join(QStringLiteral(" + "));
}

bool toggleFileExists(const QString &name) {
    return QFileInfo::exists(QDir::homePath() + QStringLiteral("/.local/state/omarchy/toggles/") + name);
}

bool hyprToggleFileExists(const QString &name) {
    return QFileInfo::exists(QDir::homePath() + QStringLiteral("/.local/state/omarchy/toggles/hypr/") + name);
}

QStringList linesOf(const QByteArray &out) {
    QStringList list;
    for (const QString &line : QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts)) {
        const QString t = line.trimmed();
        if (!t.isEmpty())
            list << t;
    }
    return list;
}

} // namespace

Backend::Backend(QObject *parent) : QObject(parent) {
    detectTools();
    readToggleFlags();
    readShellIdleTimers();
    refreshSystemInfo();
    readBatterySysfs();
    refreshHooks();
    if (!qEnvironmentVariableIsSet("OMARCHY_SETTINGS_NO_AUTO_REFRESH")) {
        QTimer::singleShot(0, this, &Backend::refreshAll);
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
    const QStringList names = {
        QStringLiteral("hyprctl"),
        QStringLiteral("wpctl"),
        QStringLiteral("nmcli"),
        QStringLiteral("bluetoothctl"),
        QStringLiteral("brightnessctl"),
        QStringLiteral("omarchy-theme-list"),
        QStringLiteral("omarchy-theme-current"),
        QStringLiteral("omarchy-theme-set"),
        QStringLiteral("omarchy-theme-bg-current"),
        QStringLiteral("omarchy-theme-bg-next"),
        QStringLiteral("omarchy-font-current"),
        QStringLiteral("omarchy-font-list"),
        QStringLiteral("omarchy-font-set"),
        QStringLiteral("omarchy-icons-current"),
        QStringLiteral("omarchy-icons-list"),
        QStringLiteral("omarchy-icons-set"),
        QStringLiteral("omarchy-toggle-theme-sync"),
        QStringLiteral("omarchy-toggle-animations"),
        QStringLiteral("omarchy-toggle-bar"),
        QStringLiteral("omarchy-toggle-nightlight"),
        QStringLiteral("omarchy-toggle-idle"),
        QStringLiteral("omarchy-toggle-screensaver"),
        QStringLiteral("omarchy-toggle-suspend"),
        QStringLiteral("omarchy-toggle-touchpad"),
        QStringLiteral("omarchy-toggle-touchscreen"),
        QStringLiteral("omarchy-toggle-fullscreen-desktop"),
        QStringLiteral("omarchy-toggle-notification-silencing"),
        QStringLiteral("omarchy-toggle-crash-capture"),
        QStringLiteral("omarchy-bar"),
        QStringLiteral("omarchy-dock"),
        QStringLiteral("omarchy-plugin-list"),
        QStringLiteral("omarchy-plugin-enable"),
        QStringLiteral("omarchy-plugin-disable"),
        QStringLiteral("omarchy-powerprofiles-list"),
        QStringLiteral("omarchy-powerprofiles-set"),
        QStringLiteral("omarchy-display-text-size"),
        QStringLiteral("omarchy-brightness-display"),
        QStringLiteral("omarchy-hyprland-monitor-internal-mirror"),
        QStringLiteral("omarchy-hyprland-monitor-scaling"),
        QStringLiteral("omarchy-hyprland-monitor-rotate"),
        QStringLiteral("omarchy-hyprland-workspace-layout-current"),
        QStringLiteral("omarchy-hyprland-workspace-layout-toggle"),
        QStringLiteral("omarchy-hyprland-window-gaps-toggle"),
        QStringLiteral("omarchy-audio-input-mute"),
        QStringLiteral("omarchy-audio-output-switch"),
        QStringLiteral("omarchy-network-status"),
        QStringLiteral("omarchy-network-speedtest"),
        QStringLiteral("omarchy-network-captive-portal"),
        QStringLiteral("omarchy-default-browser"),
        QStringLiteral("omarchy-default-editor"),
        QStringLiteral("omarchy-default-terminal"),
        QStringLiteral("omarchy-default-agent"),
        QStringLiteral("omarchy-default-dictation"),
        QStringLiteral("omarchy-version"),
        QStringLiteral("omarchy-version-channel"),
        QStringLiteral("omarchy-version-branch"),
        QStringLiteral("omarchy-update-available"),
        QStringLiteral("omarchy-update"),
        QStringLiteral("omarchy-restart-shell"),
        QStringLiteral("omarchy-restart-hyprctl"),
        QStringLiteral("omarchy-restart-audio"),
        QStringLiteral("omarchy-restart-bluetooth"),
        QStringLiteral("omarchy-restart-wifi"),
        QStringLiteral("omarchy-restart-trackpad"),
        QStringLiteral("omarchy-refresh-applications"),
        QStringLiteral("omarchy-setup-input"),
        QStringLiteral("omarchy-setup-security-sshd"),
        QStringLiteral("omarchy-setup-security-ssh-agent"),
        QStringLiteral("omarchy-setup-security-fido2"),
        QStringLiteral("omarchy-setup-security-fingerprint"),
        QStringLiteral("omarchy-setup-security-secure-boot"),
        QStringLiteral("omarchy-shell"),
        QStringLiteral("omarchy-terminal"),
        QStringLiteral("foot"),
        QStringLiteral("xdg-open"),
    };
    QVariantMap map;
    for (const QString &name : names) {
        map.insert(name, !findTool(name).isEmpty());
    }
    m_tools = map;
    emit toolsChanged();
}

void Backend::run(const QString &program, const QStringList &args, Callback onDone, int timeoutMs) {
    const QString resolved = findTool(program);
    if (resolved.isEmpty()) {
        if (onDone)
            onDone(127, {}, tr("Tool not found: %1").arg(program).toUtf8());
        return;
    }

    auto *proc = new QProcess(this);
    auto *timer = new QTimer(proc);
    timer->setSingleShot(true);
    auto locker = std::make_shared<QEventLoopLocker>();
    auto finished = std::make_shared<bool>(false);

    ++m_activeJobs;
    emit busyChanged();

    auto finish = [this, proc, onDone, locker, finished](int code, const QByteArray &out, const QByteArray &err) {
        if (*finished)
            return;
        *finished = true;
        --m_activeJobs;
        emit busyChanged();
        if (onDone)
            onDone(code, out, err);
        proc->deleteLater();
    };

    connect(timer, &QTimer::timeout, this, [proc, finish] {
        proc->kill();
        finish(-1, proc->readAllStandardOutput(), QByteArrayLiteral("Timed out"));
    });

    connect(proc, &QProcess::errorOccurred, this, [finish, proc](QProcess::ProcessError) {
        finish(-1, {}, proc->errorString().toUtf8());
    });

    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished), this,
            [proc, timer, finish](int exitCode, QProcess::ExitStatus status) {
                timer->stop();
                finish(status == QProcess::NormalExit ? exitCode : -1,
                       proc->readAllStandardOutput(),
                       proc->readAllStandardError());
            });

    timer->start(timeoutMs);
    proc->start(resolved, args);
}

void Backend::launchInTerminal(const QString &program, const QStringList &args) {
    const QString resolved = findTool(program);
    if (resolved.isEmpty()) {
        setError(tr("Tool not found: %1").arg(program));
        return;
    }
    const QString footBin = findTool(QStringLiteral("foot"));
    if (!footBin.isEmpty()) {
        QStringList termArgs = {QStringLiteral("--hold"), resolved};
        termArgs.append(args);
        if (QProcess::startDetached(footBin, termArgs)) {
            setStatus(tr("Opened %1 in terminal").arg(program));
            return;
        }
    }
    const QString omTerm = findTool(QStringLiteral("omarchy-terminal"));
    if (!omTerm.isEmpty()) {
        QStringList termArgs = {resolved};
        termArgs.append(args);
        if (QProcess::startDetached(omTerm, termArgs)) {
            setStatus(tr("Opened %1 in terminal").arg(program));
            return;
        }
    }
    setError(tr("No terminal emulator found to run %1").arg(program));
}

void Backend::setStatus(const QString &msg) {
    m_errorMessage.clear();
    m_statusMessage = msg;
    emit statusChanged();
}

void Backend::setError(const QString &msg) {
    m_statusMessage.clear();
    m_errorMessage = msg;
    emit statusChanged();
}

void Backend::clearMessages() {
    m_statusMessage.clear();
    m_errorMessage.clear();
    emit statusChanged();
}

void Backend::readToggleFlags() {
    m_themeSyncEnabled = toggleFileExists(QStringLiteral("herdr-theme-sync"));
    m_screensaverEnabled = !toggleFileExists(QStringLiteral("screensaver-off"));
    m_suspendEnabled = !toggleFileExists(QStringLiteral("suspend-off"));
    m_crashCaptureEnabled = !toggleFileExists(QStringLiteral("crash-capture-off"));
    m_barVisible = !toggleFileExists(QStringLiteral("bar-off"));
    m_fullscreenDesktop = toggleFileExists(QStringLiteral("bar-off"))
        && hyprToggleFileExists(QStringLiteral("window-no-gaps"));
    m_animationsEnabled = !toggleFileExists(QStringLiteral("animations-without-gpu"));
    const QFileInfo quietInfo(QDir::homePath() + QStringLiteral("/.local/state/omarchy/notifications/quiet.json"));
    m_dndEnabled = quietInfo.exists() && quietInfo.size() > 2;
}

void Backend::readShellIdleTimers() {
    const QString path = QDir::homePath() + QStringLiteral("/.config/omarchy/shell.json");
    QFile f(path);
    if (!f.open(QIODevice::ReadOnly))
        return;
    const auto idle = QJsonDocument::fromJson(f.readAll()).object().value(QStringLiteral("idle")).toObject();
    if (idle.contains(QStringLiteral("screensaver")))
        m_idleScreensaverSec = qMax(0, idle.value(QStringLiteral("screensaver")).toInt(150));
    if (idle.contains(QStringLiteral("lock")))
        m_idleLockSec = qMax(0, idle.value(QStringLiteral("lock")).toInt(300));
}

void Backend::refreshAll() {
    detectTools();
    readToggleFlags();
    readShellIdleTimers();
    refreshAppearance();
    refreshDisplays();
    refreshSound();
    refreshNetwork();
    refreshBluetooth();
    refreshPower();
    refreshKeyboard();
    refreshPlugins();
    refreshDefaults();
    refreshPrivacy();
    refreshUpdates();
    refreshHooks();
    refreshSystemInfo();
}

void Backend::refreshSection(const QString &section) {
    readToggleFlags();
    if (section == QStringLiteral("appearance")) refreshAppearance();
    else if (section == QStringLiteral("displays")) refreshDisplays();
    else if (section == QStringLiteral("sound")) refreshSound();
    else if (section == QStringLiteral("network")) refreshNetwork();
    else if (section == QStringLiteral("bluetooth")) refreshBluetooth();
    else if (section == QStringLiteral("power")) refreshPower();
    else if (section == QStringLiteral("keyboard")) refreshKeyboard();
    else if (section == QStringLiteral("desktop")) refreshPlugins();
    else if (section == QStringLiteral("default-apps")) refreshDefaults();
    else if (section == QStringLiteral("privacy")) refreshPrivacy();
    else if (section == QStringLiteral("updates")) refreshUpdates();
    else if (section == QStringLiteral("hooks")) refreshHooks();
    else if (section == QStringLiteral("about")) { refreshUpdates(); refreshSystemInfo(); }
    else refreshAll();
}

// ---------------------------------------------------------------------------
// Appearance
// ---------------------------------------------------------------------------

void Backend::refreshAppearance() {
    readToggleFlags();
    if (m_tools.value(QStringLiteral("omarchy-theme-current")).toBool()) {
        run(QStringLiteral("omarchy-theme-current"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_currentTheme = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-theme-list")).toBool()) {
        run(QStringLiteral("omarchy-theme-list"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_themes = linesOf(out); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-theme-bg-current")).toBool()) {
        run(QStringLiteral("omarchy-theme-bg-current"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_currentWallpaper = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-font-current")).toBool()) {
        run(QStringLiteral("omarchy-font-current"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_currentFont = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-font-list")).toBool()) {
        run(QStringLiteral("omarchy-font-list"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_fonts = linesOf(out); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-icons-current")).toBool()) {
        run(QStringLiteral("omarchy-icons-current"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_currentIconSet = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-icons-list")).toBool()) {
        run(QStringLiteral("omarchy-icons-list"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_iconSets = linesOf(out); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-bar")).toBool()) {
        run(QStringLiteral("omarchy-bar"), {QStringLiteral("background")}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_barBackground = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
        run(QStringLiteral("omarchy-bar"), {QStringLiteral("position")}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_barPosition = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-dock")).toBool()) {
        run(QStringLiteral("omarchy-dock"), {QStringLiteral("visibility")}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_dockVisibility = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
        run(QStringLiteral("omarchy-dock"), {QStringLiteral("background")}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_dockBackground = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
        run(QStringLiteral("omarchy-dock"), {QStringLiteral("position")}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_dockPosition = QString::fromUtf8(out).trimmed(); emit appearanceChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("hyprctl")).toBool()) {
        run(QStringLiteral("hyprctl"), {QStringLiteral("getoption"), QStringLiteral("animations:enabled"), QStringLiteral("-j")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) {
                    const auto obj = QJsonDocument::fromJson(out).object();
                    m_animationsEnabled = obj.value(QStringLiteral("int")).toInt(1) != 0;
                    emit appearanceChanged();
                }
            });
    }
    const QString shellToml = readTextFile(QDir::homePath() + QStringLiteral("/.config/omarchy/shell.toml"));
    static const QRegularExpression baseSizeRe(QStringLiteral(R"(base-size\s*=\s*(\d+))"));
    if (const auto m = baseSizeRe.match(shellToml); m.hasMatch()) {
        m_textSize = m.captured(1).toInt();
        emit appearanceChanged();
    }
}

void Backend::setTheme(const QString &name) {
    if (name.trimmed().isEmpty()) return;
    run(QStringLiteral("omarchy-theme-set"), {name.trimmed()}, [this, name](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            m_currentTheme = name.trimmed();
            emit appearanceChanged();
            setStatus(tr("Theme changed to %1").arg(name.trimmed()));
            QTimer::singleShot(400, this, &Backend::refreshAppearance);
        } else {
            setError(tr("Failed to switch theme: %1").arg(QString::fromUtf8(err).trimmed()));
        }
    }, 15000);
}

void Backend::nextWallpaper() {
    run(QStringLiteral("omarchy-theme-bg-next"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            setStatus(tr("Wallpaper cycled"));
            refreshAppearance();
        } else {
            setError(QString::fromUtf8(err).trimmed());
        }
    });
}

void Backend::setFont(const QString &name) {
    if (name.trimmed().isEmpty()) return;
    run(QStringLiteral("omarchy-font-set"), {name.trimmed()}, [this, name](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            m_currentFont = name.trimmed();
            emit appearanceChanged();
            setStatus(tr("Font set to %1").arg(name.trimmed()));
        } else {
            setError(tr("Failed to set font: %1").arg(QString::fromUtf8(err).trimmed()));
        }
    });
}

void Backend::setIconSet(const QString &name) {
    if (name.trimmed().isEmpty()) return;
    run(QStringLiteral("omarchy-icons-set"), {name.trimmed()}, [this, name](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            m_currentIconSet = name.trimmed();
            emit appearanceChanged();
            setStatus(tr("Icon set changed to %1").arg(name.trimmed()));
        } else {
            setError(tr("Failed to set icon set: %1").arg(QString::fromUtf8(err).trimmed()));
        }
    });
}

void Backend::toggleThemeSync() {
    run(QStringLiteral("omarchy-toggle-theme-sync"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            readToggleFlags();
            emit appearanceChanged();
            emit privacyChanged();
            setStatus(m_themeSyncEnabled ? tr("Theme sync enabled") : tr("Theme sync disabled"));
        } else {
            setError(QString::fromUtf8(err).trimmed());
        }
    });
}

void Backend::setBarBackground(const QString &mode) {
    run(QStringLiteral("omarchy-bar"), {QStringLiteral("background"), mode}, [this, mode](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_barBackground = mode; emit appearanceChanged(); setStatus(tr("Bar background set to %1").arg(mode)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setBarPosition(const QString &pos) {
    run(QStringLiteral("omarchy-bar"), {QStringLiteral("position"), pos}, [this, pos](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_barPosition = pos; emit appearanceChanged(); setStatus(tr("Bar position set to %1").arg(pos)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDockVisibility(const QString &mode) {
    run(QStringLiteral("omarchy-dock"), {QStringLiteral("visibility"), mode}, [this, mode](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_dockVisibility = mode; emit appearanceChanged(); setStatus(tr("Dock visibility set to %1").arg(mode)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDockBackground(const QString &mode) {
    run(QStringLiteral("omarchy-dock"), {QStringLiteral("background"), mode}, [this, mode](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_dockBackground = mode; emit appearanceChanged(); setStatus(tr("Dock background set to %1").arg(mode)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDockPosition(const QString &pos) {
    run(QStringLiteral("omarchy-dock"), {QStringLiteral("position"), pos}, [this, pos](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_dockPosition = pos; emit appearanceChanged(); setStatus(tr("Dock position set to %1").arg(pos)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setAnimationsEnabled(bool enabled) {
    if (m_tools.value(QStringLiteral("omarchy-toggle-animations")).toBool()) {
        run(QStringLiteral("omarchy-toggle-animations"), {enabled ? QStringLiteral("on") : QStringLiteral("off")},
            [this, enabled](int code, const QByteArray &, const QByteArray &err) {
                if (code == 0) {
                    m_animationsEnabled = enabled;
                    emit appearanceChanged();
                    setStatus(enabled ? tr("Animations enabled") : tr("Animations disabled"));
                } else {
                    setError(QString::fromUtf8(err).trimmed());
                }
            });
        return;
    }
    run(QStringLiteral("hyprctl"), {QStringLiteral("keyword"), QStringLiteral("animations:enabled"), enabled ? QStringLiteral("1") : QStringLiteral("0")},
        [this, enabled](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_animationsEnabled = enabled; emit appearanceChanged(); setStatus(enabled ? tr("Animations enabled") : tr("Animations disabled")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::setTextSize(int px) {
    const int clamped = qBound(9, px, 20);
    run(QStringLiteral("omarchy-display-text-size"), {QString::number(clamped)},
        [this, clamped](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_textSize = clamped; emit appearanceChanged(); setStatus(tr("Text size set to %1 px").arg(clamped)); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

// ---------------------------------------------------------------------------
// Displays
// ---------------------------------------------------------------------------

QVariantList Backend::parseMonitorsJson(const QByteArray &json) {
    QVariantList result;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isArray()) return result;
    for (const auto &v : doc.array()) {
        const auto obj = v.toObject();
        QVariantMap m;
        m.insert(QStringLiteral("name"), obj.value(QStringLiteral("name")).toString());
        m.insert(QStringLiteral("description"), obj.value(QStringLiteral("description")).toString());
        m.insert(QStringLiteral("make"), obj.value(QStringLiteral("make")).toString());
        m.insert(QStringLiteral("model"), obj.value(QStringLiteral("model")).toString());
        m.insert(QStringLiteral("width"), obj.value(QStringLiteral("width")).toInt());
        m.insert(QStringLiteral("height"), obj.value(QStringLiteral("height")).toInt());
        m.insert(QStringLiteral("refreshRate"), QString::number(obj.value(QStringLiteral("refreshRate")).toDouble(), 'f', 1));
        m.insert(QStringLiteral("scale"), obj.value(QStringLiteral("scale")).toDouble(1.0));
        m.insert(QStringLiteral("transform"), obj.value(QStringLiteral("transform")).toInt(0));
        m.insert(QStringLiteral("x"), obj.value(QStringLiteral("x")).toInt());
        m.insert(QStringLiteral("y"), obj.value(QStringLiteral("y")).toInt());
        m.insert(QStringLiteral("focused"), obj.value(QStringLiteral("focused")).toBool());
        m.insert(QStringLiteral("workspace"), obj.value(QStringLiteral("activeWorkspace")).toObject().value(QStringLiteral("name")).toString());
        result << m;
    }
    return result;
}

QVariantMap Backend::parseNightlightJson(const QByteArray &json) {
    QVariantMap res;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return res;
    const auto obj = doc.object();
    res.insert(QStringLiteral("enabled"), obj.value(QStringLiteral("enabled")).toBool());
    res.insert(QStringLiteral("temperature"), obj.value(QStringLiteral("temperature")).toInt(6500));
    return res;
}

void Backend::refreshDisplays() {
    if (m_tools.value(QStringLiteral("hyprctl")).toBool()) {
        run(QStringLiteral("hyprctl"), {QStringLiteral("monitors"), QStringLiteral("-j")},
            [this](int code, const QByteArray &out, const QByteArray &err) {
                if (code == 0) { m_monitors = parseMonitorsJson(out); emit displaysChanged(); }
                else setError(tr("Failed to read displays: %1").arg(QString::fromUtf8(err).trimmed()));
            });
    }
    if (m_tools.value(QStringLiteral("brightnessctl")).toBool()) {
        run(QStringLiteral("brightnessctl"), {QStringLiteral("-m")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) {
                    const QString line = QString::fromUtf8(out).trimmed().section('\n', 0, 0);
                    const QStringList parts = line.split(',');
                    if (parts.size() >= 4) {
                        QString pct = parts[3]; pct.remove('%');
                        m_brightnessPercent = pct.toInt();
                        m_brightnessAvailable = true;
                        emit displaysChanged();
                    }
                }
            });
    }
    if (m_tools.value(QStringLiteral("omarchy-toggle-nightlight")).toBool()) {
        run(QStringLiteral("omarchy-toggle-nightlight"), {QStringLiteral("--status")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) {
                    const auto parsed = parseNightlightJson(out);
                    if (!parsed.isEmpty()) {
                        m_nightlightEnabled = parsed.value(QStringLiteral("enabled")).toBool();
                        m_nightlightTemperature = parsed.value(QStringLiteral("temperature"), 6500).toInt();
                        emit displaysChanged();
                    }
                }
            });
    }
}

void Backend::setBrightness(int percent) {
    const int clamped = qBound(5, percent, 100);
    const QString prog = m_tools.value(QStringLiteral("brightnessctl")).toBool()
        ? QStringLiteral("brightnessctl") : QStringLiteral("omarchy-brightness-display");
    const QStringList args = prog == QStringLiteral("brightnessctl")
        ? QStringList{QStringLiteral("set"), QStringLiteral("%1%").arg(clamped)}
        : QStringList{QString::number(clamped)};
    run(prog, args, [this, clamped](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_brightnessPercent = clamped; emit displaysChanged(); }
        else setError(tr("Brightness change failed: %1").arg(QString::fromUtf8(err).trimmed()));
    });
}

void Backend::toggleNightlight() {
    run(QStringLiteral("omarchy-toggle-nightlight"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { refreshDisplays(); setStatus(tr("Night light toggled")); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::toggleMirrorDisplay() {
    run(QStringLiteral("omarchy-hyprland-monitor-internal-mirror"), {QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Display mirroring toggled")); refreshDisplays(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::adjustMonitorScale(const QString &monitorName, const QString &delta) {
    if (monitorName.isEmpty() || (delta != QStringLiteral("up") && delta != QStringLiteral("down")))
        return;
    run(QStringLiteral("omarchy-hyprland-monitor-scaling"), {QStringLiteral("--monitor"), monitorName, delta},
        [this, monitorName](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Updated scale for %1").arg(monitorName)); refreshDisplays(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::rotateMonitor(const QString &monitorName, const QString &degrees) {
    static const QSet<QString> allowed{QStringLiteral("0"), QStringLiteral("90"), QStringLiteral("180"), QStringLiteral("270")};
    if (monitorName.isEmpty() || !allowed.contains(degrees)) return;
    run(QStringLiteral("omarchy-hyprland-monitor-rotate"), {QStringLiteral("--monitor"), monitorName, degrees},
        [this, monitorName, degrees](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Rotated %1 to %2°").arg(monitorName, degrees)); refreshDisplays(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

// ---------------------------------------------------------------------------
// Sound
// ---------------------------------------------------------------------------

QVariantMap Backend::parseWpctlVolume(const QString &output) {
    QVariantMap res;
    static const QRegularExpression volRe(QStringLiteral(R"(Volume:\s*([0-9.]+))"));
    if (const auto m = volRe.match(output); m.hasMatch())
        res.insert(QStringLiteral("volume"), qRound(m.captured(1).toDouble() * 100.0));
    res.insert(QStringLiteral("muted"), output.contains(QStringLiteral("[MUTED]")));
    return res;
}

QVariantMap Backend::parseWpctlStatus(const QString &output) {
    QVariantMap res;
    QVariantList sinks;
    bool inAudio = false;
    bool inSinks = false;
    static const QRegularExpression sinkRe(QStringLiteral(R"(^\s*[│├└\s]*(\*)?\s*(\d+)\.\s+(.+?)\s*\[vol:\s*([0-9.]+)(?:\s+MUTED)?\]\s*$)"));

    for (const QString &line : output.split('\n')) {
        if (line.startsWith(QStringLiteral("Audio"))) { inAudio = true; inSinks = false; continue; }
        if (inAudio && line.startsWith(QStringLiteral("Video"))) break;
        if (inAudio && line.contains(QStringLiteral("Sinks:"))) { inSinks = true; continue; }
        if (inSinks && (line.contains(QStringLiteral("Sources:")) || line.contains(QStringLiteral("Filters:")) || line.contains(QStringLiteral("Streams:")))) {
            inSinks = false; continue;
        }
        if (inSinks) {
            if (const auto m = sinkRe.match(line); m.hasMatch()) {
                QVariantMap sink;
                sink.insert(QStringLiteral("isDefault"), !m.captured(1).isEmpty());
                sink.insert(QStringLiteral("id"), m.captured(2));
                sink.insert(QStringLiteral("name"), m.captured(3).trimmed());
                sink.insert(QStringLiteral("volume"), qRound(m.captured(4).toDouble() * 100.0));
                sink.insert(QStringLiteral("muted"), line.contains(QStringLiteral("MUTED")));
                sinks << sink;
            }
        }
    }
    res.insert(QStringLiteral("sinks"), sinks);
    return res;
}

void Backend::refreshSound() {
    if (!m_tools.value(QStringLiteral("wpctl")).toBool()) return;
    run(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                const auto parsed = parseWpctlVolume(QString::fromUtf8(out));
                if (parsed.contains(QStringLiteral("volume")))
                    m_volumePercent = parsed.value(QStringLiteral("volume")).toInt();
                m_muted = parsed.value(QStringLiteral("muted")).toBool();
                emit soundChanged();
            }
        });
    run(QStringLiteral("wpctl"), {QStringLiteral("get-volume"), QStringLiteral("@DEFAULT_AUDIO_SOURCE@")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                const auto parsed = parseWpctlVolume(QString::fromUtf8(out));
                if (parsed.contains(QStringLiteral("volume")))
                    m_micVolumePercent = parsed.value(QStringLiteral("volume")).toInt();
                m_micMuted = parsed.value(QStringLiteral("muted")).toBool();
                emit soundChanged();
            }
        });
    run(QStringLiteral("wpctl"), {QStringLiteral("status")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                m_audioSinks = parseWpctlStatus(QString::fromUtf8(out)).value(QStringLiteral("sinks")).toList();
                emit soundChanged();
            }
        });
}

void Backend::setVolume(int percent) {
    const int clamped = qBound(0, percent, 150);
    run(QStringLiteral("wpctl"), {QStringLiteral("set-volume"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QString::number(clamped / 100.0, 'f', 2)},
        [this, clamped](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_volumePercent = clamped; emit soundChanged(); }
            else setError(tr("Volume update failed: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

void Backend::toggleMute() {
    run(QStringLiteral("wpctl"), {QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SINK@"), QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) refreshSound();
            else setError(tr("Mute toggle failed: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

void Backend::toggleMicMute() {
    const QString prog = m_tools.value(QStringLiteral("omarchy-audio-input-mute")).toBool()
        ? QStringLiteral("omarchy-audio-input-mute") : QStringLiteral("wpctl");
    const QStringList args = prog == QStringLiteral("wpctl")
        ? QStringList{QStringLiteral("set-mute"), QStringLiteral("@DEFAULT_AUDIO_SOURCE@"), QStringLiteral("toggle")}
        : QStringList{};
    run(prog, args, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) refreshSound();
        else setError(tr("Microphone mute failed: %1").arg(QString::fromUtf8(err).trimmed()));
    });
}

void Backend::switchAudioOutput() {
    run(QStringLiteral("omarchy-audio-output-switch"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { setStatus(tr("Switched audio output")); refreshSound(); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDefaultSink(const QString &sinkId) {
    if (sinkId.isEmpty()) return;
    run(QStringLiteral("wpctl"), {QStringLiteral("set-default"), sinkId},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Audio output updated")); refreshSound(); }
            else setError(tr("Failed to switch output: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

// ---------------------------------------------------------------------------
// Network
// ---------------------------------------------------------------------------

QVariantMap Backend::parseNetworkStatus(const QString &output) {
    QVariantMap res;
    const QString line = output.trimmed().section('\n', 0, 0);
    if (line.isEmpty()) return res;
    const QStringList parts = line.split('\t');
    if (parts.size() >= 1) res.insert(QStringLiteral("kind"), parts[0]);
    if (parts.size() >= 2) res.insert(QStringLiteral("label"), parts[1]);
    if (parts.size() >= 3) res.insert(QStringLiteral("signal"), parts[2]);
    if (parts.size() >= 4) res.insert(QStringLiteral("frequency"), parts[3]);
    return res;
}

QVariantList Backend::parseNmcliWifi(const QString &output) {
    QVariantList list;
    QSet<QString> seen;
    for (const QString &line : output.split('\n', Qt::SkipEmptyParts)) {
        QStringList fields;
        QString cur;
        bool esc = false;
        for (const QChar c : line) {
            if (esc) { cur += c; esc = false; }
            else if (c == '\\') esc = true;
            else if (c == ':') { fields << cur; cur.clear(); }
            else cur += c;
        }
        fields << cur;
        if (fields.size() < 4) continue;
        const QString ssid = fields[1].trimmed();
        if (ssid.isEmpty() || seen.contains(ssid)) continue;
        seen.insert(ssid);
        QVariantMap item;
        item.insert(QStringLiteral("inUse"), fields[0].trimmed() == QStringLiteral("*"));
        item.insert(QStringLiteral("ssid"), ssid);
        item.insert(QStringLiteral("signal"), fields[2].toInt());
        item.insert(QStringLiteral("security"), fields[3].trimmed().isEmpty() ? QStringLiteral("Open") : fields[3].trimmed());
        list << item;
    }
    return list;
}

void Backend::refreshNetwork() {
    if (m_tools.value(QStringLiteral("omarchy-network-status")).toBool()) {
        run(QStringLiteral("omarchy-network-status"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_networkStatus = parseNetworkStatus(QString::fromUtf8(out)); emit networkChanged(); }
        });
    }
    if (!m_tools.value(QStringLiteral("nmcli")).toBool()) return;
    run(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("wifi")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_wifiEnabled = QString::fromUtf8(out).trimmed() == QStringLiteral("enabled"); emit networkChanged(); }
        });
    run(QStringLiteral("nmcli"), {QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("NAME,TYPE,DEVICE"), QStringLiteral("connection"), QStringLiteral("show"), QStringLiteral("--active")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                QVariantList conns;
                for (const QString &line : QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts)) {
                    const QStringList parts = line.split(':');
                    if (parts.size() >= 3) {
                        conns << QVariantMap{{QStringLiteral("name"), parts[0]}, {QStringLiteral("type"), parts[1]}, {QStringLiteral("device"), parts[2]}};
                    }
                }
                m_connections = conns;
                emit networkChanged();
            }
        });
    scanWifi();
}

void Backend::scanWifi() {
    if (!m_tools.value(QStringLiteral("nmcli")).toBool()) return;
    run(QStringLiteral("nmcli"), {QStringLiteral("-t"), QStringLiteral("-f"), QStringLiteral("IN-USE,SSID,SIGNAL,SECURITY"), QStringLiteral("dev"), QStringLiteral("wifi"), QStringLiteral("list"), QStringLiteral("--rescan"), QStringLiteral("no")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_wifiNetworks = parseNmcliWifi(QString::fromUtf8(out)); emit networkChanged(); }
        });
}

void Backend::setWifiEnabled(bool enabled) {
    run(QStringLiteral("nmcli"), {QStringLiteral("radio"), QStringLiteral("wifi"), enabled ? QStringLiteral("on") : QStringLiteral("off")},
        [this, enabled](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_wifiEnabled = enabled; emit networkChanged(); setStatus(enabled ? tr("Wi-Fi enabled") : tr("Wi-Fi disabled")); refreshNetwork(); }
            else setError(tr("Wi-Fi toggle failed: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

void Backend::connectWifi(const QString &ssid) {
    if (ssid.isEmpty()) return;
    run(QStringLiteral("nmcli"), {QStringLiteral("dev"), QStringLiteral("wifi"), QStringLiteral("connect"), ssid},
        [this, ssid](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Connected to %1").arg(ssid)); refreshNetwork(); }
            else setError(tr("Could not connect to %1: %2").arg(ssid, QString::fromUtf8(err).trimmed()));
        }, 20000);
}

void Backend::disconnectDevice(const QString &device) {
    if (device.isEmpty()) return;
    run(QStringLiteral("nmcli"), {QStringLiteral("dev"), QStringLiteral("disconnect"), device},
        [this, device](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Disconnected %1").arg(device)); refreshNetwork(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::launchNetworkSpeedtest() {
    launchInTerminal(QStringLiteral("omarchy-network-speedtest"));
}

void Backend::launchCaptivePortal() {
    const QString prog = findTool(QStringLiteral("omarchy-network-captive-portal"));
    if (prog.isEmpty()) { setError(tr("omarchy-network-captive-portal is unavailable.")); return; }
    if (QProcess::startDetached(prog, {})) setStatus(tr("Opened captive portal helper"));
    else setError(tr("Failed to open captive portal helper"));
}

// ---------------------------------------------------------------------------
// Bluetooth
// ---------------------------------------------------------------------------

void Backend::refreshBluetooth() {
    if (!m_tools.value(QStringLiteral("bluetoothctl")).toBool()) return;
    run(QStringLiteral("bluetoothctl"), {QStringLiteral("show")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                const QString text = QString::fromUtf8(out);
                m_bluetoothPowered = text.contains(QStringLiteral("Powered: yes"));
                static const QRegularExpression nameRe(QStringLiteral(R"(Alias:\s*(.+))"));
                if (const auto m = nameRe.match(text); m.hasMatch())
                    m_bluetoothController = m.captured(1).trimmed();
                emit bluetoothChanged();
            }
        });
    run(QStringLiteral("bluetoothctl"), {QStringLiteral("devices")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                QVariantList devices;
                static const QRegularExpression devRe(QStringLiteral(R"(^Device\s+([0-9A-Fa-f:]{17})\s+(.+)$)"));
                for (const QString &line : QString::fromUtf8(out).split('\n', Qt::SkipEmptyParts)) {
                    if (const auto m = devRe.match(line.trimmed()); m.hasMatch()) {
                        devices << QVariantMap{{QStringLiteral("mac"), m.captured(1)}, {QStringLiteral("name"), m.captured(2).trimmed()}, {QStringLiteral("connected"), false}};
                    }
                }
                m_bluetoothDevices = devices;
                emit bluetoothChanged();
                run(QStringLiteral("bluetoothctl"), {QStringLiteral("devices"), QStringLiteral("Connected")},
                    [this](int c2, const QByteArray &out2, const QByteArray &) {
                        if (c2 == 0) {
                            const QString connectedText = QString::fromUtf8(out2);
                            for (int i = 0; i < m_bluetoothDevices.size(); ++i) {
                                auto d = m_bluetoothDevices[i].toMap();
                                d.insert(QStringLiteral("connected"), connectedText.contains(d.value(QStringLiteral("mac")).toString()));
                                m_bluetoothDevices[i] = d;
                            }
                            emit bluetoothChanged();
                        }
                    });
            }
        });
}

void Backend::setBluetoothPowered(bool powered) {
    run(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), powered ? QStringLiteral("on") : QStringLiteral("off")},
        [this, powered](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_bluetoothPowered = powered; emit bluetoothChanged(); setStatus(powered ? tr("Bluetooth enabled") : tr("Bluetooth disabled")); }
            else setError(tr("Bluetooth toggle failed: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

void Backend::toggleBluetoothDevice(const QString &mac, bool connectDev) {
    if (mac.isEmpty()) return;
    run(QStringLiteral("bluetoothctl"), {connectDev ? QStringLiteral("connect") : QStringLiteral("disconnect"), mac},
        [this, connectDev](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(connectDev ? tr("Device connected") : tr("Device disconnected")); refreshBluetooth(); }
            else setError(QString::fromUtf8(err).trimmed());
        }, 15000);
}

// ---------------------------------------------------------------------------
// Power & Idle
// ---------------------------------------------------------------------------

QVariantMap Backend::parseIdleStatusJson(const QByteArray &json) {
    QVariantMap res;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return res;
    const auto obj = doc.object();
    res.insert(QStringLiteral("enabled"), obj.value(QStringLiteral("enabled")).toBool(true));
    res.insert(QStringLiteral("tooltip"), obj.value(QStringLiteral("tooltip")).toString());
    return res;
}

QByteArray Backend::mergeShellIdleJson(const QByteArray &existingJson, int screensaverSec, int lockSec, bool *ok) {
    QJsonParseError err{};
    QJsonDocument doc = QJsonDocument::fromJson(existingJson, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        if (ok) *ok = false;
        return {};
    }
    QJsonObject root = doc.object();
    QJsonObject idle = root.value(QStringLiteral("idle")).toObject();
    idle.insert(QStringLiteral("screensaver"), qMax(0, screensaverSec));
    idle.insert(QStringLiteral("lock"), qMax(0, lockSec));
    root.insert(QStringLiteral("idle"), idle);
    if (ok) *ok = true;
    return QJsonDocument(root).toJson(QJsonDocument::Indented);
}

void Backend::readBatterySysfs() {
    QDir psDir(QStringLiteral("/sys/class/power_supply"));
    m_batteryPresent = false;
    m_acOnline = false;
    for (const QString &entry : psDir.entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString base = psDir.filePath(entry);
        const QString type = readTextFile(base + QStringLiteral("/type"));
        if (type == QStringLiteral("Mains") && readTextFile(base + QStringLiteral("/online")) == QStringLiteral("1")) {
            m_acOnline = true;
        } else if (type == QStringLiteral("Battery") && !m_batteryPresent) {
            m_batteryPresent = true;
            m_batteryPercent = readTextFile(base + QStringLiteral("/capacity")).toInt();
            m_batteryState = readTextFile(base + QStringLiteral("/status"));
            const qint64 powerUw = readTextFile(base + QStringLiteral("/power_now")).toLongLong();
            m_batteryPower = powerUw > 0 ? (QString::number(powerUw / 1000000.0, 'f', 1) + QStringLiteral(" W")) : QString();
            const qint64 full = readTextFile(base + QStringLiteral("/energy_full")).toLongLong();
            const qint64 design = readTextFile(base + QStringLiteral("/energy_full_design")).toLongLong();
            m_batteryHealth = (full > 0 && design > 0) ? (QString::number(qRound(full * 100.0 / design)) + QStringLiteral("%")) : QString();
        }
    }
    emit powerChanged();
}

void Backend::refreshPower() {
    readToggleFlags();
    readShellIdleTimers();
    readBatterySysfs();
    if (m_tools.value(QStringLiteral("omarchy-powerprofiles-list")).toBool()) {
        run(QStringLiteral("omarchy-powerprofiles-list"), {},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) { m_powerProfiles = linesOf(out); emit powerChanged(); }
            });
    }
    if (!findTool(QStringLiteral("powerprofilesctl")).isEmpty()) {
        run(QStringLiteral("powerprofilesctl"), {QStringLiteral("get")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) { m_currentPowerProfile = QString::fromUtf8(out).trimmed(); emit powerChanged(); }
            });
    }
    if (m_tools.value(QStringLiteral("omarchy-toggle-idle")).toBool()) {
        run(QStringLiteral("omarchy-toggle-idle"), {QStringLiteral("status")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) {
                    const auto parsed = parseIdleStatusJson(out);
                    if (!parsed.isEmpty()) {
                        m_idleAllowed = parsed.value(QStringLiteral("enabled"), true).toBool();
                        m_idleTooltip = parsed.value(QStringLiteral("tooltip")).toString();
                        emit powerChanged();
                        emit privacyChanged();
                    }
                }
            });
    }
}

void Backend::setPowerProfile(const QString &profile) {
    if (profile.isEmpty()) return;
    run(QStringLiteral("omarchy-powerprofiles-set"), {profile},
        [this, profile](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_currentPowerProfile = profile; emit powerChanged(); setStatus(tr("Power profile set to %1").arg(profile)); }
            else setError(tr("Failed to set power profile: %1").arg(QString::fromUtf8(err).trimmed()));
        });
}

void Backend::toggleIdleAllowed() {
    run(QStringLiteral("omarchy-toggle-idle"), {QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Idle behavior updated")); refreshPower(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::toggleScreensaver() {
    run(QStringLiteral("omarchy-toggle-screensaver"), {},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { readToggleFlags(); emit powerChanged(); emit privacyChanged(); setStatus(m_screensaverEnabled ? tr("Screensaver enabled") : tr("Screensaver disabled")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::toggleSuspend() {
    run(QStringLiteral("omarchy-toggle-suspend"), {},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { readToggleFlags(); emit powerChanged(); setStatus(m_suspendEnabled ? tr("Suspend enabled") : tr("Suspend disabled")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::saveIdleTimers(int screensaverSec, int lockSec) {
    const QString path = QDir::homePath() + QStringLiteral("/.config/omarchy/shell.json");
    QFile in(path);
    if (!in.open(QIODevice::ReadOnly)) {
        setError(tr("Could not read shell.json."));
        return;
    }
    bool ok = false;
    const QByteArray updated = mergeShellIdleJson(in.readAll(), screensaverSec, lockSec, &ok);
    in.close();
    if (!ok) {
        setError(tr("shell.json is not valid JSON; refusing to overwrite."));
        return;
    }
    QSaveFile out(path);
    out.setDirectWriteFallback(false);
    if (!out.open(QIODevice::WriteOnly) || out.write(updated) != updated.size() || !out.commit()) {
        setError(tr("Failed to save idle timers to shell.json."));
        return;
    }
    m_idleScreensaverSec = qMax(0, screensaverSec);
    m_idleLockSec = qMax(0, lockSec);
    emit powerChanged();
    setStatus(tr("Saved idle timers (screensaver %1s, lock %2s)").arg(m_idleScreensaverSec).arg(m_idleLockSec));
}

// ---------------------------------------------------------------------------
// Keyboard & Input
// ---------------------------------------------------------------------------

QVariantList Backend::parseBindsJson(const QByteArray &json) {
    QVariantList result;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isArray()) return result;
    for (const auto &v : doc.array()) {
        const auto obj = v.toObject();
        const QString key = obj.value(QStringLiteral("key")).toString();
        if (key.isEmpty()) continue;
        const QString mods = modMaskToString(obj.value(QStringLiteral("modmask")).toInt());
        const QString combo = mods.isEmpty() ? key : (mods + QStringLiteral(" + ") + key);
        const QString desc = obj.value(QStringLiteral("description")).toString();
        const QString disp = obj.value(QStringLiteral("dispatcher")).toString();
        const QString arg = obj.value(QStringLiteral("arg")).toString();
        result << QVariantMap{
            {QStringLiteral("combo"), combo},
            {QStringLiteral("description"), desc.isEmpty() ? disp : desc},
            {QStringLiteral("action"), arg.isEmpty() ? disp : (disp + QStringLiteral(" ") + arg)},
        };
    }
    return result;
}

void Backend::refreshKeyboard() {
    readToggleFlags();
    if (m_tools.value(QStringLiteral("omarchy-hyprland-workspace-layout-current")).toBool()) {
        run(QStringLiteral("omarchy-hyprland-workspace-layout-current"), {},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) { m_workspaceLayout = QString::fromUtf8(out).trimmed(); emit keyboardChanged(); }
            });
    }
    if (!m_tools.value(QStringLiteral("hyprctl")).toBool()) return;
    run(QStringLiteral("hyprctl"), {QStringLiteral("devices"), QStringLiteral("-j")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) {
                QVariantList kbs;
                const auto arr = QJsonDocument::fromJson(out).object().value(QStringLiteral("keyboards")).toArray();
                for (const auto &v : arr) {
                    const auto obj = v.toObject();
                    kbs << QVariantMap{
                        {QStringLiteral("name"), obj.value(QStringLiteral("name")).toString()},
                        {QStringLiteral("layout"), obj.value(QStringLiteral("active_keymap")).toString()},
                        {QStringLiteral("main"), obj.value(QStringLiteral("main")).toBool()},
                    };
                }
                m_keyboards = kbs;
                emit keyboardChanged();
            }
        });
    run(QStringLiteral("hyprctl"), {QStringLiteral("binds"), QStringLiteral("-j")},
        [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_shortcuts = parseBindsJson(out); emit keyboardChanged(); }
        });
}

void Backend::toggleTouchpad() {
    run(QStringLiteral("omarchy-toggle-touchpad"), {QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) setStatus(tr("Touchpad toggled"));
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::toggleTouchscreen() {
    run(QStringLiteral("omarchy-toggle-touchscreen"), {QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) setStatus(tr("Touchscreen toggled"));
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::cycleWorkspaceLayout() {
    run(QStringLiteral("omarchy-hyprland-workspace-layout-toggle"), {},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Workspace layout cycled")); refreshKeyboard(); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::setWorkspaceLayout(const QString &layout) {
    static const QSet<QString> allowed{QStringLiteral("dwindle"), QStringLiteral("floating"), QStringLiteral("scrolling")};
    if (!allowed.contains(layout)) return;
    run(QStringLiteral("omarchy-hyprland-workspace-layout-toggle"), {layout},
        [this, layout](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { m_workspaceLayout = layout; emit keyboardChanged(); setStatus(tr("Workspace layout set to %1").arg(layout)); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::toggleWindowGaps() {
    run(QStringLiteral("omarchy-hyprland-window-gaps-toggle"), {},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { readToggleFlags(); emit keyboardChanged(); setStatus(tr("Window gaps toggled")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::toggleFullscreenDesktop() {
    run(QStringLiteral("omarchy-toggle-fullscreen-desktop"), {},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { readToggleFlags(); emit keyboardChanged(); emit pluginsChanged(); setStatus(tr("Fullscreen desktop toggled")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::launchInputSetup() {
    launchInTerminal(QStringLiteral("omarchy-setup-input"));
}

// ---------------------------------------------------------------------------
// Desktop, Dock & Plugins (+ WacOS IPC)
// ---------------------------------------------------------------------------

QVariantList Backend::parsePluginList(const QString &output) {
    QVariantList result;
    static const QRegularExpression rowRe(QStringLiteral(R"(^(\S+)\s+(enabled|disabled)\s+(\S+)\s+(\S+)\s+(.+)$)"));
    for (const QString &raw : output.split('\n', Qt::SkipEmptyParts)) {
        const QString line = raw.trimmed();
        if (line.startsWith(QStringLiteral("ID"))) continue;
        if (const auto m = rowRe.match(line); m.hasMatch()) {
            const QString id = m.captured(1);
            result << QVariantMap{
                {QStringLiteral("id"), id},
                {QStringLiteral("enabled"), m.captured(2) == QStringLiteral("enabled")},
                {QStringLiteral("source"), m.captured(3)},
                {QStringLiteral("kind"), m.captured(4)},
                {QStringLiteral("name"), m.captured(5).trimmed()},
                {QStringLiteral("isWacos"), id.contains(QStringLiteral("wacos")) || id == QStringLiteral("gopi.lock")},
            };
        }
    }
    return result;
}

QVariantMap Backend::parseWidgetsStatusJson(const QByteArray &json) {
    QVariantMap res;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return res;
    const auto obj = doc.object();
    res.insert(QStringLiteral("available"), true);
    res.insert(QStringLiteral("widgetsVisible"), obj.value(QStringLiteral("widgetsVisible")).toBool());
    res.insert(QStringLiteral("preset"), obj.value(QStringLiteral("preset")).toString());
    res.insert(QStringLiteral("side"), obj.value(QStringLiteral("side")).toString());
    res.insert(QStringLiteral("clockMode"), obj.value(QStringLiteral("clockMode")).toString());
    return res;
}

QVariantMap Backend::parseHotcornersStatusJson(const QByteArray &json) {
    QVariantMap res;
    const auto doc = QJsonDocument::fromJson(json);
    if (!doc.isObject()) return res;
    const auto obj = doc.object();
    res.insert(QStringLiteral("available"), true);
    res.insert(QStringLiteral("active"), obj.value(QStringLiteral("active")).toBool());
    res.insert(QStringLiteral("delayMs"), obj.value(QStringLiteral("delayMs")).toInt(320));
    res.insert(QStringLiteral("corners"), obj.value(QStringLiteral("corners")).toObject().toVariantMap());
    QStringList actions;
    for (const auto &v : obj.value(QStringLiteral("allowedActions")).toArray())
        actions << v.toString();
    res.insert(QStringLiteral("allowedActions"), actions);
    return res;
}

void Backend::refreshPlugins() {
    readToggleFlags();
    if (m_tools.value(QStringLiteral("omarchy-plugin-list")).toBool()) {
        run(QStringLiteral("omarchy-plugin-list"), {},
            [this](int code, const QByteArray &out, const QByteArray &) {
                if (code == 0) { m_plugins = parsePluginList(QString::fromUtf8(out)); emit pluginsChanged(); }
            });
    }
    if (m_tools.value(QStringLiteral("omarchy-shell")).toBool()) {
        run(QStringLiteral("omarchy-shell"), {QStringLiteral("gopi.wacos-widgets"), QStringLiteral("status")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                m_widgetsState = (code == 0) ? parseWidgetsStatusJson(out) : QVariantMap{{QStringLiteral("available"), false}};
                emit pluginsChanged();
            }, 3000);
        run(QStringLiteral("omarchy-shell"), {QStringLiteral("gopi.wacos-hotcorners"), QStringLiteral("status")},
            [this](int code, const QByteArray &out, const QByteArray &) {
                m_hotcornersState = (code == 0) ? parseHotcornersStatusJson(out) : QVariantMap{{QStringLiteral("available"), false}};
                emit pluginsChanged();
            }, 3000);
    }
}

void Backend::toggleBarVisible() {
    run(QStringLiteral("omarchy-toggle-bar"), {QStringLiteral("toggle")},
        [this](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { readToggleFlags(); emit pluginsChanged(); setStatus(m_barVisible ? tr("Menu bar shown") : tr("Menu bar hidden")); }
            else setError(QString::fromUtf8(err).trimmed());
        });
}

void Backend::setPluginEnabled(const QString &id, bool enabled) {
    if (id.isEmpty()) return;
    const QString tool = enabled ? QStringLiteral("omarchy-plugin-enable") : QStringLiteral("omarchy-plugin-disable");
    run(tool, {id}, [this, id, enabled](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { setStatus(enabled ? tr("Enabled %1").arg(id) : tr("Disabled %1").arg(id)); refreshPlugins(); }
        else setError(tr("Failed to update %1: %2").arg(id, QString::fromUtf8(err).trimmed()));
    }, 12000);
}

void Backend::callWidgetsIpc(const QString &method, const QString &arg) {
    static const QSet<QString> allowed{QStringLiteral("show"), QStringLiteral("hide"), QStringLiteral("toggle"), QStringLiteral("openGallery"), QStringLiteral("setPreset"), QStringLiteral("setSide"), QStringLiteral("setClockMode")};
    if (!allowed.contains(method)) return;
    QStringList args = {QStringLiteral("gopi.wacos-widgets"), method};
    if (!arg.isEmpty()) args << arg;
    run(QStringLiteral("omarchy-shell"), args, [this, method](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { setStatus(tr("Updated desktop widgets (%1)").arg(method)); refreshPlugins(); }
        else setError(QString::fromUtf8(err).trimmed());
    }, 4000);
}

void Backend::setHotcornersEnabled(bool enabled) {
    run(QStringLiteral("omarchy-shell"), {QStringLiteral("gopi.wacos-hotcorners"), QStringLiteral("setEnabled"), enabled ? QStringLiteral("true") : QStringLiteral("false")},
        [this, enabled](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(enabled ? tr("Hot Corners enabled") : tr("Hot Corners disabled")); refreshPlugins(); }
            else setError(QString::fromUtf8(err).trimmed());
        }, 4000);
}

void Backend::setHotcornerAction(const QString &corner, const QString &action) {
    if (corner.isEmpty() || action.isEmpty()) return;
    run(QStringLiteral("omarchy-shell"), {QStringLiteral("gopi.wacos-hotcorners"), QStringLiteral("setCorner"), corner, action},
        [this, corner, action](int code, const QByteArray &, const QByteArray &err) {
            if (code == 0) { setStatus(tr("Hot Corner %1 set to %2").arg(corner, action)); refreshPlugins(); }
            else setError(QString::fromUtf8(err).trimmed());
        }, 4000);
}

// ---------------------------------------------------------------------------
// Default Apps
// ---------------------------------------------------------------------------

void Backend::refreshDefaults() {
    auto query = [this](const QString &tool, QString *dest) {
        if (!m_tools.value(tool).toBool()) return;
        run(tool, {}, [this, dest](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { *dest = QString::fromUtf8(out).trimmed(); emit defaultsChanged(); }
        });
    };
    query(QStringLiteral("omarchy-default-browser"), &m_defaultBrowser);
    query(QStringLiteral("omarchy-default-editor"), &m_defaultEditor);
    query(QStringLiteral("omarchy-default-terminal"), &m_defaultTerminal);
    query(QStringLiteral("omarchy-default-agent"), &m_defaultAgent);
    query(QStringLiteral("omarchy-default-dictation"), &m_defaultDictation);
}

void Backend::setDefaultBrowser(const QString &id) {
    run(QStringLiteral("omarchy-default-browser"), {id}, [this, id](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_defaultBrowser = id; emit defaultsChanged(); setStatus(tr("Default browser set to %1").arg(id)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDefaultEditor(const QString &id) {
    run(QStringLiteral("omarchy-default-editor"), {id}, [this, id](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_defaultEditor = id; emit defaultsChanged(); setStatus(tr("Default editor set to %1").arg(id)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDefaultTerminal(const QString &id) {
    run(QStringLiteral("omarchy-default-terminal"), {id}, [this, id](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_defaultTerminal = id; emit defaultsChanged(); setStatus(tr("Default terminal set to %1").arg(id)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::setDefaultAgent(const QString &id) {
    run(QStringLiteral("omarchy-default-agent"), {QStringLiteral("--select"), id}, [this, id](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) { m_defaultAgent = id; emit defaultsChanged(); setStatus(tr("Default agent set to %1").arg(id)); }
        else setError(QString::fromUtf8(err).trimmed());
    });
}

void Backend::launchDictationInstaller(const QString &id) {
    run(QStringLiteral("omarchy-default-dictation"), {id}, [this, id](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) setStatus(tr("Opened dictation setup for %1").arg(id));
        else setError(QString::fromUtf8(err).trimmed());
    });
}

// ---------------------------------------------------------------------------
// Notifications & Privacy
// ---------------------------------------------------------------------------

void Backend::refreshPrivacy() {
    readToggleFlags();
    QVariantMap sec;
    sec.insert(QStringLiteral("sshAgent"), m_tools.value(QStringLiteral("omarchy-setup-security-ssh-agent")).toBool());
    sec.insert(QStringLiteral("sshd"), m_tools.value(QStringLiteral("omarchy-setup-security-sshd")).toBool());
    sec.insert(QStringLiteral("fido2"), m_tools.value(QStringLiteral("omarchy-setup-security-fido2")).toBool());
    sec.insert(QStringLiteral("fingerprint"), m_tools.value(QStringLiteral("omarchy-setup-security-fingerprint")).toBool());
    sec.insert(QStringLiteral("secureBoot"), m_tools.value(QStringLiteral("omarchy-setup-security-secure-boot")).toBool());
    m_securitySummary = sec;
    emit privacyChanged();
}

void Backend::toggleDnd() {
    run(QStringLiteral("omarchy-toggle-notification-silencing"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            QTimer::singleShot(150, this, [this] {
                readToggleFlags();
                emit privacyChanged();
                setStatus(m_dndEnabled ? tr("Do Not Disturb enabled") : tr("Do Not Disturb disabled"));
            });
        } else {
            setError(QString::fromUtf8(err).trimmed());
        }
    });
}

void Backend::toggleCrashCapture() {
    run(QStringLiteral("omarchy-toggle-crash-capture"), {}, [this](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) {
            readToggleFlags();
            emit privacyChanged();
            setStatus(m_crashCaptureEnabled ? tr("Crash capture enabled") : tr("Crash capture disabled"));
        } else {
            setError(QString::fromUtf8(err).trimmed());
        }
    });
}

void Backend::runSecuritySetupInTerminal(const QString &toolName) {
    static const QSet<QString> allowed{
        QStringLiteral("omarchy-setup-security-ssh-agent"),
        QStringLiteral("omarchy-setup-security-sshd"),
        QStringLiteral("omarchy-setup-security-fido2"),
        QStringLiteral("omarchy-setup-security-fingerprint"),
        QStringLiteral("omarchy-setup-security-secure-boot"),
    };
    if (!allowed.contains(toolName)) return;
    launchInTerminal(toolName);
}

// ---------------------------------------------------------------------------
// System & Updates
// ---------------------------------------------------------------------------

void Backend::refreshUpdates() {
    if (m_tools.value(QStringLiteral("omarchy-version")).toBool()) {
        run(QStringLiteral("omarchy-version"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_omarchyVersion = QString::fromUtf8(out).trimmed(); emit updatesChanged(); emit systemInfoChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-version-channel")).toBool()) {
        run(QStringLiteral("omarchy-version-channel"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_omarchyChannel = QString::fromUtf8(out).trimmed(); emit updatesChanged(); emit systemInfoChanged(); }
        });
    }
    if (m_tools.value(QStringLiteral("omarchy-version-branch")).toBool()) {
        run(QStringLiteral("omarchy-version-branch"), {}, [this](int code, const QByteArray &out, const QByteArray &) {
            if (code == 0) { m_omarchyBranch = QString::fromUtf8(out).trimmed(); emit updatesChanged(); }
        });
    }
}

void Backend::checkForUpdates() {
    m_updateCheckText = tr("Checking for updates…");
    emit updatesChanged();
    run(QStringLiteral("omarchy-update-available"), {}, [this](int code, const QByteArray &out, const QByteArray &err) {
        const QString text = QString::fromUtf8(out).trimmed();
        if (code == 0) {
            m_updateCheckText = text.isEmpty() ? tr("Updates available") : text;
        } else if (!err.trimmed().isEmpty()) {
            m_updateCheckText = QString::fromUtf8(err).trimmed();
        } else {
            m_updateCheckText = tr("System is up to date");
        }
        emit updatesChanged();
    }, 20000);
}

void Backend::restartService(const QString &toolName) {
    // omarchy-restart-trackpad requires sudo, so always run it interactively in a terminal.
    if (toolName == QStringLiteral("omarchy-restart-trackpad")) {
        launchInTerminal(toolName);
        return;
    }
    static const QSet<QString> allowed{
        QStringLiteral("omarchy-restart-shell"),
        QStringLiteral("omarchy-restart-hyprctl"),
        QStringLiteral("omarchy-restart-audio"),
        QStringLiteral("omarchy-restart-bluetooth"),
        QStringLiteral("omarchy-restart-wifi"),
        QStringLiteral("omarchy-refresh-applications"),
    };
    if (!allowed.contains(toolName)) return;
    run(toolName, {}, [this, toolName](int code, const QByteArray &, const QByteArray &err) {
        if (code == 0) setStatus(tr("Ran %1").arg(toolName));
        else setError(tr("%1 failed: %2").arg(toolName, QString::fromUtf8(err).trimmed()));
    }, 20000);
}

void Backend::openUpdateTerminal() {
    launchInTerminal(QStringLiteral("omarchy-update"));
}

// ---------------------------------------------------------------------------
// Hooks & Automation
// ---------------------------------------------------------------------------

QVariantList Backend::scanHooksDir(const QString &hooksRoot) {
    QVariantList result;
    const QStringList groups = {
        QStringLiteral("theme-set.d"),
        QStringLiteral("post-boot.d"),
        QStringLiteral("font-set.d"),
        QStringLiteral("battery-low.d"),
        QStringLiteral("post-update.d"),
    };
    for (const QString &group : groups) {
        const QDir dir(hooksRoot + QStringLiteral("/") + group);
        if (!dir.exists()) continue;
        for (const QFileInfo &fi : dir.entryInfoList(QDir::Files | QDir::NoDotAndDotDot, QDir::Name)) {
            const QString name = fi.fileName();
            const bool isSample = name.endsWith(QStringLiteral(".sample"));
            const bool exec = fi.isExecutable() && !isSample;
            const QString status = isSample ? QStringLiteral("sample")
                : (exec ? QStringLiteral("active") : QStringLiteral("disabled"));
            result << QVariantMap{
                {QStringLiteral("group"), group},
                {QStringLiteral("name"), name},
                {QStringLiteral("status"), status},
                {QStringLiteral("executable"), exec},
                {QStringLiteral("sizeBytes"), fi.size()},
            };
        }
    }
    return result;
}

void Backend::refreshHooks() {
    m_hooks = scanHooksDir(QDir::homePath() + QStringLiteral("/.config/omarchy/hooks"));
    emit hooksChanged();
}

void Backend::openHooksFolder() {
    const QString path = QDir::homePath() + QStringLiteral("/.config/omarchy/hooks");
    const QString opener = findTool(QStringLiteral("xdg-open"));
    if (opener.isEmpty()) { setError(tr("xdg-open is unavailable.")); return; }
    if (!QProcess::startDetached(opener, {path}))
        setError(tr("Could not open hooks folder."));
}

// ---------------------------------------------------------------------------
// About This Computer
// ---------------------------------------------------------------------------

void Backend::refreshSystemInfo() {
    QVariantMap info;
    info.insert(QStringLiteral("hostname"), QSysInfo::machineHostName());
    info.insert(QStringLiteral("os"), QSysInfo::prettyProductName());
    info.insert(QStringLiteral("kernel"), QSysInfo::kernelType() + QStringLiteral(" ") + QSysInfo::kernelVersion());
    info.insert(QStringLiteral("arch"), QSysInfo::currentCpuArchitecture());

    const QString cpuInfo = readTextFile(QStringLiteral("/proc/cpuinfo"));
    static const QRegularExpression cpuRe(QStringLiteral(R"(model name\s*:\s*(.+))"));
    if (const auto m = cpuRe.match(cpuInfo); m.hasMatch())
        info.insert(QStringLiteral("cpu"), m.captured(1).trimmed());

    const QString memInfo = readTextFile(QStringLiteral("/proc/meminfo"));
    static const QRegularExpression memTotalRe(QStringLiteral(R"(MemTotal:\s*(\d+)\s*kB)"));
    static const QRegularExpression memAvailRe(QStringLiteral(R"(MemAvailable:\s*(\d+)\s*kB)"));
    if (const auto m = memTotalRe.match(memInfo); m.hasMatch()) {
        const double totalGb = m.captured(1).toDouble() / (1024.0 * 1024.0);
        info.insert(QStringLiteral("memTotal"), QString::number(totalGb, 'f', 1) + QStringLiteral(" GB"));
        if (const auto ma = memAvailRe.match(memInfo); ma.hasMatch()) {
            const double availGb = ma.captured(1).toDouble() / (1024.0 * 1024.0);
            info.insert(QStringLiteral("memUsed"), QString::number(totalGb - availGb, 'f', 1) + QStringLiteral(" GB"));
        }
    }

    const QStorageInfo root = QStorageInfo::root();
    if (root.isValid()) {
        const double totalGb = root.bytesTotal() / (1024.0 * 1024.0 * 1024.0);
        const double freeGb = root.bytesAvailable() / (1024.0 * 1024.0 * 1024.0);
        info.insert(QStringLiteral("diskTotal"), QString::number(totalGb, 'f', 0) + QStringLiteral(" GB"));
        info.insert(QStringLiteral("diskUsed"), QString::number(totalGb - freeGb, 'f', 0) + QStringLiteral(" GB"));
        info.insert(QStringLiteral("fsType"), QString::fromLatin1(root.fileSystemType()));
    }

    m_systemInfo = info;
    emit systemInfoChanged();
}

void Backend::openCompanion(const QString &desktopId) {
    QString binPath = findTool(desktopId);
    if (binPath.isEmpty()) {
        if (desktopId == QStringLiteral("wacos-force-quit"))
            binPath = QStringLiteral("/home/gopi/Projects/omarchy-shell/apps/force-quit/build/wacos-force-quit");
        else if (desktopId == QStringLiteral("wacos-time-machine"))
            binPath = QStringLiteral("/home/gopi/Projects/omarchy-shell/apps/time-machine/build/wacos-time-machine");
    }
    if (!binPath.isEmpty() && QFile::exists(binPath)) {
        if (!QProcess::startDetached(binPath, {}))
            setError(tr("Failed to launch %1").arg(desktopId));
    } else {
        setError(tr("Companion app not available: %1").arg(desktopId));
    }
}
