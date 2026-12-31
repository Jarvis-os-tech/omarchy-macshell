#pragma once

#include <functional>

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class Backend : public QObject {
    Q_OBJECT

    // Tool availability
    Q_PROPERTY(QVariantMap tools READ tools NOTIFY toolsChanged)

    // UI state / feedback
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY statusChanged)

    // Appearance
    Q_PROPERTY(QString currentTheme READ currentTheme NOTIFY appearanceChanged)
    Q_PROPERTY(QStringList themes READ themes NOTIFY appearanceChanged)
    Q_PROPERTY(QString currentWallpaper READ currentWallpaper NOTIFY appearanceChanged)
    Q_PROPERTY(QString currentFont READ currentFont NOTIFY appearanceChanged)
    Q_PROPERTY(QStringList fonts READ fonts NOTIFY appearanceChanged)
    Q_PROPERTY(QString currentIconSet READ currentIconSet NOTIFY appearanceChanged)
    Q_PROPERTY(QStringList iconSets READ iconSets NOTIFY appearanceChanged)
    Q_PROPERTY(bool themeSyncEnabled READ themeSyncEnabled NOTIFY appearanceChanged)
    Q_PROPERTY(QString barBackground READ barBackground NOTIFY appearanceChanged)
    Q_PROPERTY(QString barPosition READ barPosition NOTIFY appearanceChanged)
    Q_PROPERTY(QString dockVisibility READ dockVisibility NOTIFY appearanceChanged)
    Q_PROPERTY(QString dockBackground READ dockBackground NOTIFY appearanceChanged)
    Q_PROPERTY(QString dockPosition READ dockPosition NOTIFY appearanceChanged)
    Q_PROPERTY(bool animationsEnabled READ animationsEnabled NOTIFY appearanceChanged)
    Q_PROPERTY(int textSize READ textSize NOTIFY appearanceChanged)

    // Displays
    Q_PROPERTY(QVariantList monitors READ monitors NOTIFY displaysChanged)
    Q_PROPERTY(int brightnessPercent READ brightnessPercent NOTIFY displaysChanged)
    Q_PROPERTY(bool brightnessAvailable READ brightnessAvailable NOTIFY displaysChanged)
    Q_PROPERTY(bool nightlightEnabled READ nightlightEnabled NOTIFY displaysChanged)
    Q_PROPERTY(int nightlightTemperature READ nightlightTemperature NOTIFY displaysChanged)

    // Sound
    Q_PROPERTY(int volumePercent READ volumePercent NOTIFY soundChanged)
    Q_PROPERTY(bool muted READ muted NOTIFY soundChanged)
    Q_PROPERTY(int micVolumePercent READ micVolumePercent NOTIFY soundChanged)
    Q_PROPERTY(bool micMuted READ micMuted NOTIFY soundChanged)
    Q_PROPERTY(QVariantList audioSinks READ audioSinks NOTIFY soundChanged)

    // Network
    Q_PROPERTY(bool wifiEnabled READ wifiEnabled NOTIFY networkChanged)
    Q_PROPERTY(QVariantMap networkStatus READ networkStatus NOTIFY networkChanged)
    Q_PROPERTY(QVariantList connections READ connections NOTIFY networkChanged)
    Q_PROPERTY(QVariantList wifiNetworks READ wifiNetworks NOTIFY networkChanged)

    // Bluetooth
    Q_PROPERTY(bool bluetoothPowered READ bluetoothPowered NOTIFY bluetoothChanged)
    Q_PROPERTY(QString bluetoothController READ bluetoothController NOTIFY bluetoothChanged)
    Q_PROPERTY(QVariantList bluetoothDevices READ bluetoothDevices NOTIFY bluetoothChanged)

    // Power & Idle
    Q_PROPERTY(bool batteryPresent READ batteryPresent NOTIFY powerChanged)
    Q_PROPERTY(int batteryPercent READ batteryPercent NOTIFY powerChanged)
    Q_PROPERTY(QString batteryState READ batteryState NOTIFY powerChanged)
    Q_PROPERTY(QString batteryPower READ batteryPower NOTIFY powerChanged)
    Q_PROPERTY(QString batteryHealth READ batteryHealth NOTIFY powerChanged)
    Q_PROPERTY(bool acOnline READ acOnline NOTIFY powerChanged)
    Q_PROPERTY(QStringList powerProfiles READ powerProfiles NOTIFY powerChanged)
    Q_PROPERTY(QString currentPowerProfile READ currentPowerProfile NOTIFY powerChanged)
    Q_PROPERTY(bool idleAllowed READ idleAllowed NOTIFY powerChanged)
    Q_PROPERTY(QString idleTooltip READ idleTooltip NOTIFY powerChanged)
    Q_PROPERTY(bool screensaverEnabled READ screensaverEnabled NOTIFY powerChanged)
    Q_PROPERTY(bool suspendEnabled READ suspendEnabled NOTIFY powerChanged)
    Q_PROPERTY(int idleScreensaverSec READ idleScreensaverSec NOTIFY powerChanged)
    Q_PROPERTY(int idleLockSec READ idleLockSec NOTIFY powerChanged)

    // Keyboard & Input
    Q_PROPERTY(QVariantList keyboards READ keyboards NOTIFY keyboardChanged)
    Q_PROPERTY(QVariantList shortcuts READ shortcuts NOTIFY keyboardChanged)
    Q_PROPERTY(QString workspaceLayout READ workspaceLayout NOTIFY keyboardChanged)
    Q_PROPERTY(bool fullscreenDesktop READ fullscreenDesktop NOTIFY keyboardChanged)

    // Desktop, Dock & Plugins (+ WacOS live IPC modules)
    Q_PROPERTY(bool barVisible READ barVisible NOTIFY pluginsChanged)
    Q_PROPERTY(QVariantList plugins READ plugins NOTIFY pluginsChanged)
    Q_PROPERTY(QVariantMap widgetsState READ widgetsState NOTIFY pluginsChanged)
    Q_PROPERTY(QVariantMap hotcornersState READ hotcornersState NOTIFY pluginsChanged)

    // Default Apps
    Q_PROPERTY(QString defaultBrowser READ defaultBrowser NOTIFY defaultsChanged)
    Q_PROPERTY(QString defaultEditor READ defaultEditor NOTIFY defaultsChanged)
    Q_PROPERTY(QString defaultTerminal READ defaultTerminal NOTIFY defaultsChanged)
    Q_PROPERTY(QString defaultAgent READ defaultAgent NOTIFY defaultsChanged)
    Q_PROPERTY(QString defaultDictation READ defaultDictation NOTIFY defaultsChanged)

    // Notifications & Privacy
    Q_PROPERTY(bool dndEnabled READ dndEnabled NOTIFY privacyChanged)
    Q_PROPERTY(bool crashCaptureEnabled READ crashCaptureEnabled NOTIFY privacyChanged)
    Q_PROPERTY(QVariantMap securitySummary READ securitySummary NOTIFY privacyChanged)

    // System & Updates
    Q_PROPERTY(QString omarchyVersion READ omarchyVersion NOTIFY updatesChanged)
    Q_PROPERTY(QString omarchyChannel READ omarchyChannel NOTIFY updatesChanged)
    Q_PROPERTY(QString omarchyBranch READ omarchyBranch NOTIFY updatesChanged)
    Q_PROPERTY(QString updateCheckText READ updateCheckText NOTIFY updatesChanged)

    // Hooks & Automation
    Q_PROPERTY(QVariantList hooks READ hooks NOTIFY hooksChanged)

    // About
    Q_PROPERTY(QVariantMap systemInfo READ systemInfo NOTIFY systemInfoChanged)

public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;

    QVariantMap tools() const { return m_tools; }
    bool busy() const { return m_activeJobs > 0; }
    QString statusMessage() const { return m_statusMessage; }
    QString errorMessage() const { return m_errorMessage; }

    QString currentTheme() const { return m_currentTheme; }
    QStringList themes() const { return m_themes; }
    QString currentWallpaper() const { return m_currentWallpaper; }
    QString currentFont() const { return m_currentFont; }
    QStringList fonts() const { return m_fonts; }
    QString currentIconSet() const { return m_currentIconSet; }
    QStringList iconSets() const { return m_iconSets; }
    bool themeSyncEnabled() const { return m_themeSyncEnabled; }
    QString barBackground() const { return m_barBackground; }
    QString barPosition() const { return m_barPosition; }
    QString dockVisibility() const { return m_dockVisibility; }
    QString dockBackground() const { return m_dockBackground; }
    QString dockPosition() const { return m_dockPosition; }
    bool animationsEnabled() const { return m_animationsEnabled; }
    int textSize() const { return m_textSize; }

    QVariantList monitors() const { return m_monitors; }
    int brightnessPercent() const { return m_brightnessPercent; }
    bool brightnessAvailable() const { return m_brightnessAvailable; }
    bool nightlightEnabled() const { return m_nightlightEnabled; }
    int nightlightTemperature() const { return m_nightlightTemperature; }

    int volumePercent() const { return m_volumePercent; }
    bool muted() const { return m_muted; }
    int micVolumePercent() const { return m_micVolumePercent; }
    bool micMuted() const { return m_micMuted; }
    QVariantList audioSinks() const { return m_audioSinks; }

    bool wifiEnabled() const { return m_wifiEnabled; }
    QVariantMap networkStatus() const { return m_networkStatus; }
    QVariantList connections() const { return m_connections; }
    QVariantList wifiNetworks() const { return m_wifiNetworks; }

    bool bluetoothPowered() const { return m_bluetoothPowered; }
    QString bluetoothController() const { return m_bluetoothController; }
    QVariantList bluetoothDevices() const { return m_bluetoothDevices; }

    bool batteryPresent() const { return m_batteryPresent; }
    int batteryPercent() const { return m_batteryPercent; }
    QString batteryState() const { return m_batteryState; }
    QString batteryPower() const { return m_batteryPower; }
    QString batteryHealth() const { return m_batteryHealth; }
    bool acOnline() const { return m_acOnline; }
    QStringList powerProfiles() const { return m_powerProfiles; }
    QString currentPowerProfile() const { return m_currentPowerProfile; }
    bool idleAllowed() const { return m_idleAllowed; }
    QString idleTooltip() const { return m_idleTooltip; }
    bool screensaverEnabled() const { return m_screensaverEnabled; }
    bool suspendEnabled() const { return m_suspendEnabled; }
    int idleScreensaverSec() const { return m_idleScreensaverSec; }
    int idleLockSec() const { return m_idleLockSec; }

    QVariantList keyboards() const { return m_keyboards; }
    QVariantList shortcuts() const { return m_shortcuts; }
    QString workspaceLayout() const { return m_workspaceLayout; }
    bool fullscreenDesktop() const { return m_fullscreenDesktop; }

    bool barVisible() const { return m_barVisible; }
    QVariantList plugins() const { return m_plugins; }
    QVariantMap widgetsState() const { return m_widgetsState; }
    QVariantMap hotcornersState() const { return m_hotcornersState; }

    QString defaultBrowser() const { return m_defaultBrowser; }
    QString defaultEditor() const { return m_defaultEditor; }
    QString defaultTerminal() const { return m_defaultTerminal; }
    QString defaultAgent() const { return m_defaultAgent; }
    QString defaultDictation() const { return m_defaultDictation; }

    bool dndEnabled() const { return m_dndEnabled; }
    bool crashCaptureEnabled() const { return m_crashCaptureEnabled; }
    QVariantMap securitySummary() const { return m_securitySummary; }

    QString omarchyVersion() const { return m_omarchyVersion; }
    QString omarchyChannel() const { return m_omarchyChannel; }
    QString omarchyBranch() const { return m_omarchyBranch; }
    QString updateCheckText() const { return m_updateCheckText; }

    QVariantList hooks() const { return m_hooks; }

    QVariantMap systemInfo() const { return m_systemInfo; }

    // Refresh actions
    Q_INVOKABLE void refreshAll();
    Q_INVOKABLE void refreshSection(const QString &section);
    Q_INVOKABLE void clearMessages();

    // Appearance actions
    Q_INVOKABLE void setTheme(const QString &name);
    Q_INVOKABLE void nextWallpaper();
    Q_INVOKABLE void setFont(const QString &name);
    Q_INVOKABLE void setIconSet(const QString &name);
    Q_INVOKABLE void toggleThemeSync();
    Q_INVOKABLE void setBarBackground(const QString &mode);
    Q_INVOKABLE void setBarPosition(const QString &pos);
    Q_INVOKABLE void setDockVisibility(const QString &mode);
    Q_INVOKABLE void setDockBackground(const QString &mode);
    Q_INVOKABLE void setDockPosition(const QString &pos);
    Q_INVOKABLE void setAnimationsEnabled(bool enabled);
    Q_INVOKABLE void setTextSize(int px);

    // Displays actions
    Q_INVOKABLE void setBrightness(int percent);
    Q_INVOKABLE void toggleNightlight();
    Q_INVOKABLE void toggleMirrorDisplay();
    Q_INVOKABLE void adjustMonitorScale(const QString &monitorName, const QString &delta);
    Q_INVOKABLE void rotateMonitor(const QString &monitorName, const QString &degrees);

    // Sound actions
    Q_INVOKABLE void setVolume(int percent);
    Q_INVOKABLE void toggleMute();
    Q_INVOKABLE void toggleMicMute();
    Q_INVOKABLE void switchAudioOutput();
    Q_INVOKABLE void setDefaultSink(const QString &sinkId);

    // Network actions
    Q_INVOKABLE void setWifiEnabled(bool enabled);
    Q_INVOKABLE void scanWifi();
    Q_INVOKABLE void connectWifi(const QString &ssid);
    Q_INVOKABLE void disconnectDevice(const QString &device);
    Q_INVOKABLE void launchNetworkSpeedtest();
    Q_INVOKABLE void launchCaptivePortal();

    // Bluetooth actions
    Q_INVOKABLE void setBluetoothPowered(bool powered);
    Q_INVOKABLE void toggleBluetoothDevice(const QString &mac, bool connect);

    // Power & Idle actions
    Q_INVOKABLE void setPowerProfile(const QString &profile);
    Q_INVOKABLE void toggleIdleAllowed();
    Q_INVOKABLE void toggleScreensaver();
    Q_INVOKABLE void toggleSuspend();
    Q_INVOKABLE void saveIdleTimers(int screensaverSec, int lockSec);

    // Keyboard & Input actions
    Q_INVOKABLE void toggleTouchpad();
    Q_INVOKABLE void toggleTouchscreen();
    Q_INVOKABLE void cycleWorkspaceLayout();
    Q_INVOKABLE void setWorkspaceLayout(const QString &layout);
    Q_INVOKABLE void toggleWindowGaps();
    Q_INVOKABLE void toggleFullscreenDesktop();
    Q_INVOKABLE void launchInputSetup();

    // Desktop, Dock & Plugins (+ WacOS IPC) actions
    Q_INVOKABLE void toggleBarVisible();
    Q_INVOKABLE void setPluginEnabled(const QString &id, bool enabled);
    Q_INVOKABLE void callWidgetsIpc(const QString &method, const QString &arg = {});
    Q_INVOKABLE void setHotcornersEnabled(bool enabled);
    Q_INVOKABLE void setHotcornerAction(const QString &corner, const QString &action);

    // Default Apps actions
    Q_INVOKABLE void setDefaultBrowser(const QString &id);
    Q_INVOKABLE void setDefaultEditor(const QString &id);
    Q_INVOKABLE void setDefaultTerminal(const QString &id);
    Q_INVOKABLE void setDefaultAgent(const QString &id);
    Q_INVOKABLE void launchDictationInstaller(const QString &id);

    // Privacy & Security actions
    Q_INVOKABLE void toggleDnd();
    Q_INVOKABLE void toggleCrashCapture();
    Q_INVOKABLE void runSecuritySetupInTerminal(const QString &toolName);

    // System & Updates actions
    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void restartService(const QString &toolName);
    Q_INVOKABLE void openUpdateTerminal();

    // Hooks actions
    Q_INVOKABLE void openHooksFolder();

    // Companion app launchers
    Q_INVOKABLE void openCompanion(const QString &desktopId);

    // Pure parsing & merge helpers exposed for unit tests
    static QVariantList parseMonitorsJson(const QByteArray &json);
    static QVariantMap parseWpctlStatus(const QString &output);
    static QVariantMap parseWpctlVolume(const QString &output);
    static QVariantList parseNmcliWifi(const QString &output);
    static QVariantList parsePluginList(const QString &output);
    static QVariantList parseBindsJson(const QByteArray &json);
    static QVariantMap parseNightlightJson(const QByteArray &json);
    static QVariantMap parseIdleStatusJson(const QByteArray &json);
    static QVariantMap parseNetworkStatus(const QString &output);
    static QVariantMap parseHotcornersStatusJson(const QByteArray &json);
    static QVariantMap parseWidgetsStatusJson(const QByteArray &json);
    static QVariantList scanHooksDir(const QString &hooksRoot);
    static QByteArray mergeShellIdleJson(const QByteArray &existingJson, int screensaverSec, int lockSec, bool *ok = nullptr);

signals:
    void toolsChanged();
    void busyChanged();
    void statusChanged();
    void appearanceChanged();
    void displaysChanged();
    void soundChanged();
    void networkChanged();
    void bluetoothChanged();
    void powerChanged();
    void keyboardChanged();
    void pluginsChanged();
    void defaultsChanged();
    void privacyChanged();
    void updatesChanged();
    void hooksChanged();
    void systemInfoChanged();

private:
    using Callback = std::function<void(int exitCode, const QByteArray &out, const QByteArray &err)>;
    void run(const QString &program, const QStringList &args, Callback onDone, int timeoutMs = 8000);
    void launchInTerminal(const QString &program, const QStringList &args = {});
    void setStatus(const QString &msg);
    void setError(const QString &msg);
    void detectTools();
    void readToggleFlags();
    void readShellIdleTimers();
    void refreshAppearance();
    void refreshDisplays();
    void refreshSound();
    void refreshNetwork();
    void refreshBluetooth();
    void refreshPower();
    void refreshKeyboard();
    void refreshPlugins();
    void refreshDefaults();
    void refreshPrivacy();
    void refreshUpdates();
    void refreshHooks();
    void refreshSystemInfo();
    void readBatterySysfs();

    QVariantMap m_tools;
    int m_activeJobs = 0;
    QString m_statusMessage;
    QString m_errorMessage;

    QString m_currentTheme;
    QStringList m_themes;
    QString m_currentWallpaper;
    QString m_currentFont;
    QStringList m_fonts;
    QString m_currentIconSet;
    QStringList m_iconSets;
    bool m_themeSyncEnabled = false;
    QString m_barBackground;
    QString m_barPosition;
    QString m_dockVisibility;
    QString m_dockBackground;
    QString m_dockPosition;
    bool m_animationsEnabled = true;
    int m_textSize = 12;

    QVariantList m_monitors;
    int m_brightnessPercent = 0;
    bool m_brightnessAvailable = false;
    bool m_nightlightEnabled = false;
    int m_nightlightTemperature = 6500;

    int m_volumePercent = 0;
    bool m_muted = false;
    int m_micVolumePercent = 0;
    bool m_micMuted = false;
    QVariantList m_audioSinks;

    bool m_wifiEnabled = false;
    QVariantMap m_networkStatus;
    QVariantList m_connections;
    QVariantList m_wifiNetworks;

    bool m_bluetoothPowered = false;
    QString m_bluetoothController;
    QVariantList m_bluetoothDevices;

    bool m_batteryPresent = false;
    int m_batteryPercent = 0;
    QString m_batteryState;
    QString m_batteryPower;
    QString m_batteryHealth;
    bool m_acOnline = false;
    QStringList m_powerProfiles;
    QString m_currentPowerProfile;
    bool m_idleAllowed = true;
    QString m_idleTooltip;
    bool m_screensaverEnabled = true;
    bool m_suspendEnabled = true;
    int m_idleScreensaverSec = 150;
    int m_idleLockSec = 300;

    QVariantList m_keyboards;
    QVariantList m_shortcuts;
    QString m_workspaceLayout;
    bool m_fullscreenDesktop = false;

    bool m_barVisible = true;
    QVariantList m_plugins;
    QVariantMap m_widgetsState;
    QVariantMap m_hotcornersState;

    QString m_defaultBrowser;
    QString m_defaultEditor;
    QString m_defaultTerminal;
    QString m_defaultAgent;
    QString m_defaultDictation;

    bool m_dndEnabled = false;
    bool m_crashCaptureEnabled = true;
    QVariantMap m_securitySummary;

    QString m_omarchyVersion;
    QString m_omarchyChannel;
    QString m_omarchyBranch;
    QString m_updateCheckText;

    QVariantList m_hooks;

    QVariantMap m_systemInfo;
};
