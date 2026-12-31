#pragma once

#include <QFileSystemWatcher>
#include <QImage>
#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

// Photo Booth state, camera discovery, filter processing, countdown shutter,
// and persistent filmstrip library in ~/Pictures/Photo Booth/.
class Backend : public QObject {
    Q_OBJECT
    // 0 = Photo, 1 = Video
    Q_PROPERTY(int captureMode READ captureMode WRITE setCaptureMode NOTIFY stateChanged)
    Q_PROPERTY(int activeFilter READ activeFilter WRITE setActiveFilter NOTIFY filterChanged)
    Q_PROPERTY(QVariantList filters READ filters CONSTANT)
    Q_PROPERTY(bool showEffects READ showEffects WRITE setShowEffects NOTIFY stateChanged)
    Q_PROPERTY(bool mirror READ mirror WRITE setMirror NOTIFY stateChanged)
    Q_PROPERTY(bool countdownEnabled READ countdownEnabled WRITE setCountdownEnabled NOTIFY stateChanged)
    Q_PROPERTY(bool flashEnabled READ flashEnabled WRITE setFlashEnabled NOTIFY stateChanged)
    Q_PROPERTY(int countdownValue READ countdownValue NOTIFY countdownChanged)
    Q_PROPERTY(bool isCountingDown READ isCountingDown NOTIFY countdownChanged)
    Q_PROPERTY(bool isRecording READ isRecording NOTIFY recordingChanged)
    Q_PROPERTY(int recordingSeconds READ recordingSeconds NOTIFY recordingChanged)
    Q_PROPERTY(QString recordingLabel READ recordingLabel NOTIFY recordingChanged)

    Q_PROPERTY(bool hasCamera READ hasCamera NOTIFY cameraChanged)
    Q_PROPERTY(bool liveCameraEnabled READ liveCameraEnabled NOTIFY cameraChanged)
    Q_PROPERTY(bool testPreviewMode READ testPreviewMode WRITE setTestPreviewMode NOTIFY cameraChanged)
    Q_PROPERTY(QString activeCameraName READ activeCameraName NOTIFY cameraChanged)
    Q_PROPERTY(QString activeCameraId READ activeCameraId NOTIFY cameraChanged)
    Q_PROPERTY(QVariantList cameras READ cameras NOTIFY cameraChanged)
    Q_PROPERTY(int selectedCameraIndex READ selectedCameraIndex WRITE setSelectedCameraIndex NOTIFY cameraChanged)
    Q_PROPERTY(QString cameraError READ cameraError NOTIFY cameraChanged)

    Q_PROPERTY(QString libraryPath READ libraryPath CONSTANT)
    Q_PROPERTY(QVariantList libraryItems READ libraryItems NOTIFY libraryChanged)
    Q_PROPERTY(int selectedItemIndex READ selectedItemIndex NOTIFY selectionChanged)
    Q_PROPERTY(QVariantMap selectedItem READ selectedItem NOTIFY selectionChanged)
    Q_PROPERTY(bool viewingSavedItem READ viewingSavedItem NOTIFY selectionChanged)
    Q_PROPERTY(int previewVersion READ previewVersion NOTIFY previewChanged)

    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusChanged)
    Q_PROPERTY(bool statusIsError READ statusIsError NOTIFY statusChanged)

public:
    explicit Backend(const QString &libraryDir = {}, bool disableLiveCamera = false, QObject *parent = nullptr);

    int captureMode() const { return m_captureMode; }
    void setCaptureMode(int mode);

    int activeFilter() const { return m_activeFilter; }
    void setActiveFilter(int index);

    QVariantList filters() const;

    bool showEffects() const { return m_showEffects; }
    void setShowEffects(bool show);

    bool mirror() const { return m_mirror; }
    void setMirror(bool mirror);

    bool countdownEnabled() const { return m_countdownEnabled; }
    void setCountdownEnabled(bool enabled);

    bool flashEnabled() const { return m_flashEnabled; }
    void setFlashEnabled(bool enabled);

    int countdownValue() const { return m_countdownValue; }
    bool isCountingDown() const { return m_countdownValue > 0; }
    bool isRecording() const { return m_isRecording; }
    int recordingSeconds() const { return m_recordingSeconds; }
    QString recordingLabel() const;

    bool hasCamera() const { return !m_cameras.isEmpty(); }
    bool liveCameraEnabled() const { return m_liveCameraEnabled && !m_testPreviewMode && !m_cameras.isEmpty() && !m_disableLiveCamera; }
    bool testPreviewMode() const { return m_testPreviewMode; }
    void setTestPreviewMode(bool enabled);

    QString activeCameraName() const;
    QString activeCameraId() const;
    QVariantList cameras() const { return m_cameras; }
    int selectedCameraIndex() const { return m_selectedCameraIndex; }
    void setSelectedCameraIndex(int index);
    QString cameraError() const { return m_cameraError; }

    QString libraryPath() const { return m_libraryPath; }
    QVariantList libraryItems() const { return m_libraryItems; }
    int selectedItemIndex() const { return m_selectedItemIndex; }
    QVariantMap selectedItem() const;
    bool viewingSavedItem() const { return m_selectedItemIndex >= 0 && m_selectedItemIndex < m_libraryItems.size(); }
    int previewVersion() const { return m_previewVersion; }

    QString statusMessage() const { return m_statusMessage; }
    bool statusIsError() const { return m_statusIsError; }

    // Called by PreviewProvider and unit tests.
    QImage renderPreviewImage(int filterIndex, bool thumb = false) const;
    static QImage applyFilter(const QImage &src, int filterIndex);
    static QImage generateStudioSample(const QSize &size = QSize(960, 640));

    Q_INVOKABLE void refreshCameras();
    Q_INVOKABLE void reportCameraError(const QString &message);
    Q_INVOKABLE void clearCameraError();
    Q_INVOKABLE void refreshLibrary();

    Q_INVOKABLE void triggerShutter();
    Q_INVOKABLE void cancelCountdown();
    Q_INVOKABLE void setRecordingState(bool recording);
    Q_INVOKABLE QString nextPhotoPath() const;
    Q_INVOKABLE QString nextVideoPath() const;
    Q_INVOKABLE bool saveSnapshotImage(const QImage &image);
    Q_INVOKABLE bool finalizeCapturedPhoto(const QString &tempPath);
    Q_INVOKABLE bool captureTestFrame();
    Q_INVOKABLE bool importPhotoFile(const QString &filePath);

    Q_INVOKABLE void selectItem(int index);
    Q_INVOKABLE void backToCamera();
    Q_INVOKABLE bool deleteItem(const QString &path);
    Q_INVOKABLE void openItem(const QString &path);
    Q_INVOKABLE void revealItem(const QString &path);
    Q_INVOKABLE void openLibraryFolder();
    Q_INVOKABLE void clearStatus();
    Q_INVOKABLE void browseForPhoto();

signals:
    void stateChanged();
    void filterChanged();
    void countdownChanged();
    void recordingChanged();
    void cameraChanged();
    void libraryChanged();
    void selectionChanged();
    void previewChanged();
    void statusChanged();
    void flashRequested();
    void capturePhotoRequested(const QString &targetPath);
    void toggleVideoRecordRequested(bool start, const QString &targetPath);
    void photoImported(const QString &path);

private slots:
    void onCountdownTick();
    void onRecordingTick();
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    QString buildUniquePath(const QString &extension) const;
    bool writeFilteredJpeg(const QImage &image, const QString &path);
    void setStatus(const QString &message, bool isError = false);
    void finishCountdown();
    void watchLibrary();

    QString m_libraryPath;
    bool m_disableLiveCamera = false;
    int m_captureMode = 0; // 0 = Photo, 1 = Video
    int m_activeFilter = 0;
    bool m_showEffects = true;
    bool m_mirror = true;
    bool m_countdownEnabled = true;
    bool m_flashEnabled = true;
    int m_countdownValue = 0;
    bool m_isRecording = false;
    int m_recordingSeconds = 0;

    QVariantList m_cameras;
    int m_selectedCameraIndex = -1;
    bool m_liveCameraEnabled = false;
    bool m_testPreviewMode = false;
    QString m_cameraError;

    QVariantList m_libraryItems;
    int m_selectedItemIndex = -1;
    QImage m_sourcePreviewImage;
    int m_previewVersion = 1;

    QString m_statusMessage;
    bool m_statusIsError = false;
    bool m_portalBusy = false;
    QString m_portalHandle;

    QTimer m_countdownTimer;
    QTimer m_recordTimer;
    QFileSystemWatcher m_watcher;
};
