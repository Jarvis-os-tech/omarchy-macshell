#include "backend.h"
#include "previewprovider.h"

#include <QCameraDevice>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLinearGradient>
#include <QMediaDevices>
#include <QPainter>
#include <QProcess>
#include <QRadialGradient>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <QUuid>
#include <algorithm>
#include <cmath>

namespace {

QString defaultLibraryPath() {
    QString pics = QStandardPaths::writableLocation(QStandardPaths::PicturesLocation);
    if (pics.isEmpty())
        pics = QDir::homePath() + "/Pictures";
    return pics + "/Photo Booth";
}

bool isVideoExt(const QString &ext) {
    return ext == "mp4" || ext == "mov" || ext == "m4v" || ext == "mkv" || ext == "webm";
}

bool isPhotoExt(const QString &ext) {
    return ext == "jpg" || ext == "jpeg" || ext == "png" || ext == "webp";
}

inline int clampByte(double v) {
    return std::clamp(static_cast<int>(std::lround(v)), 0, 255);
}

} // namespace

PreviewProvider::PreviewProvider(Backend *backend)
    : QQuickImageProvider(QQuickImageProvider::Image), m_backend(backend) {}

QImage PreviewProvider::requestImage(const QString &id, QSize *size, const QSize &requestedSize) {
    // Supported IDs:
    //   "live/<filterIndex>/<ver>"
    //   "thumb/<filterIndex>/<ver>"
    const QStringList parts = id.split('/');
    const bool isThumb = !parts.isEmpty() && parts.first() == "thumb";
    const int filterIndex = parts.size() >= 2 ? parts[1].toInt() : 0;
    QImage img = m_backend ? m_backend->renderPreviewImage(filterIndex, isThumb)
                           : Backend::generateStudioSample(isThumb ? QSize(160, 106) : QSize(960, 640));
    if (requestedSize.isValid() && !requestedSize.isEmpty())
        img = img.scaled(requestedSize, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    if (size)
        *size = img.size();
    return img;
}

Backend::Backend(const QString &libraryDir, bool disableLiveCamera, QObject *parent)
    : QObject(parent),
      m_libraryPath(libraryDir.isEmpty() ? defaultLibraryPath() : libraryDir),
      m_disableLiveCamera(disableLiveCamera) {
    m_sourcePreviewImage = generateStudioSample(QSize(960, 640));

    m_countdownTimer.setInterval(850);
    connect(&m_countdownTimer, &QTimer::timeout, this, &Backend::onCountdownTick);

    m_recordTimer.setInterval(1000);
    connect(&m_recordTimer, &QTimer::timeout, this, &Backend::onRecordingTick);

    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { refreshLibrary(); });

    QDir().mkpath(m_libraryPath);
    watchLibrary();
    refreshLibrary();
    refreshCameras();

    // Activate live camera only when a real display and camera are present and not disabled.
    if (!m_disableLiveCamera && !m_cameras.isEmpty()) {
        m_liveCameraEnabled = true;
    } else if (m_disableLiveCamera) {
        m_testPreviewMode = true;
    }
}

QVariantList Backend::filters() const {
    return {
        QVariantMap{{"index", 0}, {"id", "normal"}, {"name", tr("Normal")}},
        QVariantMap{{"index", 1}, {"id", "mono"}, {"name", tr("Mono")}},
        QVariantMap{{"index", 2}, {"id", "sepia"}, {"name", tr("Sepia")}},
        QVariantMap{{"index", 3}, {"id", "vivid"}, {"name", tr("Vivid")}},
        QVariantMap{{"index", 4}, {"id", "cool"}, {"name", tr("Cool")}},
        QVariantMap{{"index", 5}, {"id", "vintage"}, {"name", tr("Vintage")}},
    };
}

void Backend::setCaptureMode(int mode) {
    const int clamped = std::clamp(mode, 0, 1);
    if (m_captureMode == clamped || m_isRecording || isCountingDown())
        return;
    m_captureMode = clamped;
    emit stateChanged();
}

void Backend::setActiveFilter(int index) {
    const int clamped = std::clamp(index, 0, 5);
    if (m_activeFilter == clamped)
        return;
    m_activeFilter = clamped;
    emit filterChanged();
}

void Backend::setShowEffects(bool show) {
    if (m_showEffects == show)
        return;
    m_showEffects = show;
    emit stateChanged();
}

void Backend::setMirror(bool mirror) {
    if (m_mirror == mirror)
        return;
    m_mirror = mirror;
    emit stateChanged();
    emit previewChanged();
}

void Backend::setCountdownEnabled(bool enabled) {
    if (m_countdownEnabled == enabled)
        return;
    m_countdownEnabled = enabled;
    emit stateChanged();
}

void Backend::setFlashEnabled(bool enabled) {
    if (m_flashEnabled == enabled)
        return;
    m_flashEnabled = enabled;
    emit stateChanged();
}

QString Backend::recordingLabel() const {
    const int m = m_recordingSeconds / 60;
    const int s = m_recordingSeconds % 60;
    return QString("%1:%2").arg(m, 2, 10, QChar('0')).arg(s, 2, 10, QChar('0'));
}

void Backend::setTestPreviewMode(bool enabled) {
    if (m_testPreviewMode == enabled)
        return;
    m_testPreviewMode = enabled;
    if (enabled)
        m_cameraError.clear();
    emit cameraChanged();
    emit previewChanged();
}

QString Backend::activeCameraName() const {
    if (m_testPreviewMode)
        return tr("Test Preview");
    if (m_selectedCameraIndex >= 0 && m_selectedCameraIndex < m_cameras.size())
        return m_cameras[m_selectedCameraIndex].toMap().value("description").toString();
    return tr("No Camera Detected");
}

QString Backend::activeCameraId() const {
    if (m_selectedCameraIndex >= 0 && m_selectedCameraIndex < m_cameras.size())
        return m_cameras[m_selectedCameraIndex].toMap().value("id").toString();
    return {};
}

void Backend::setSelectedCameraIndex(int index) {
    if (index < 0 || index >= m_cameras.size() || m_selectedCameraIndex == index)
        return;
    m_selectedCameraIndex = index;
    m_testPreviewMode = false;
    m_cameraError.clear();
    m_liveCameraEnabled = !m_disableLiveCamera;
    emit cameraChanged();
}

QVariantMap Backend::selectedItem() const {
    if (viewingSavedItem())
        return m_libraryItems[m_selectedItemIndex].toMap();
    return {};
}

void Backend::refreshCameras() {
    m_cameras.clear();
    if (!m_disableLiveCamera) {
        const auto devices = QMediaDevices::videoInputs();
        for (int i = 0; i < devices.size(); ++i) {
            QVariantMap row;
            row.insert("index", i);
            row.insert("id", QString::fromUtf8(devices[i].id()));
            row.insert("description", devices[i].description());
            row.insert("isDefault", devices[i].isDefault());
            m_cameras.append(row);
        }
    }
    if (m_cameras.isEmpty()) {
        m_selectedCameraIndex = -1;
        m_liveCameraEnabled = false;
    } else {
        int defIdx = 0;
        for (int i = 0; i < m_cameras.size(); ++i)
            if (m_cameras[i].toMap().value("isDefault").toBool())
                defIdx = i;
        m_selectedCameraIndex = defIdx;
        m_liveCameraEnabled = !m_disableLiveCamera;
    }
    emit cameraChanged();
}

void Backend::reportCameraError(const QString &message) {
    m_cameraError = message;
    m_liveCameraEnabled = false;
    setStatus(message, true);
    emit cameraChanged();
}

void Backend::clearCameraError() {
    m_cameraError.clear();
    if (!m_cameras.isEmpty() && !m_disableLiveCamera) {
        m_liveCameraEnabled = true;
        m_testPreviewMode = false;
    }
    emit cameraChanged();
}

void Backend::watchLibrary() {
    const auto old = m_watcher.directories();
    if (!old.isEmpty())
        m_watcher.removePaths(old);
    if (QFileInfo::exists(m_libraryPath))
        m_watcher.addPath(m_libraryPath);
}

void Backend::refreshLibrary() {
    const QString prevSelectedPath = viewingSavedItem()
                                         ? m_libraryItems[m_selectedItemIndex].toMap().value("path").toString()
                                         : QString();

    m_libraryItems.clear();
    QDir dir(m_libraryPath);
    if (dir.exists()) {
        const auto entries = dir.entryInfoList(QDir::Files | QDir::Readable, QDir::Time | QDir::Reversed);
        for (const QFileInfo &fi : entries) {
            const QString ext = fi.suffix().toLower();
            const bool isVid = isVideoExt(ext);
            if (!isVid && !isPhotoExt(ext))
                continue;
            QVariantMap item;
            item.insert("path", fi.absoluteFilePath());
            item.insert("url", QUrl::fromLocalFile(fi.absoluteFilePath()).toString());
            item.insert("name", fi.fileName());
            item.insert("isVideo", isVid);
            item.insert("sizeBytes", fi.size());
            item.insert("modified", fi.lastModified().toString(Qt::ISODate));
            m_libraryItems.append(item);
        }
    }

    int newIdx = -1;
    if (!prevSelectedPath.isEmpty()) {
        for (int i = 0; i < m_libraryItems.size(); ++i) {
            if (m_libraryItems[i].toMap().value("path").toString() == prevSelectedPath) {
                newIdx = i;
                break;
            }
        }
    }
    m_selectedItemIndex = newIdx;
    emit libraryChanged();
    emit selectionChanged();
}

QImage Backend::generateStudioSample(const QSize &size) {
    QImage img(size, QImage::Format_ARGB32_Premultiplied);
    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);

    const double w = size.width();
    const double h = size.height();

    // Soft Tahoe-inspired studio gradient backdrop.
    QLinearGradient bg(0, 0, w, h);
    bg.setColorAt(0.0, QColor("#1c2541"));
    bg.setColorAt(0.45, QColor("#3a506b"));
    bg.setColorAt(1.0, QColor("#5bc0be"));
    p.fillRect(img.rect(), bg);

    // Warm studio key light halo.
    QRadialGradient keyLight(QPointF(w * 0.34, h * 0.32), w * 0.42);
    keyLight.setColorAt(0.0, QColor(255, 224, 178, 120));
    keyLight.setColorAt(0.55, QColor(255, 160, 122, 48));
    keyLight.setColorAt(1.0, QColor(0, 0, 0, 0));
    p.fillRect(img.rect(), keyLight);

    // Abstract bokeh spheres for verifying color filters vividly.
    p.setPen(Qt::NoPen);
    p.setBrush(QColor(255, 99, 132, 135));
    p.drawEllipse(QPointF(w * 0.78, h * 0.28), w * 0.13, w * 0.13);
    p.setBrush(QColor(255, 214, 10, 125));
    p.drawEllipse(QPointF(w * 0.22, h * 0.70), w * 0.11, w * 0.11);
    p.setBrush(QColor(191, 90, 242, 110));
    p.drawEllipse(QPointF(w * 0.72, h * 0.74), w * 0.15, w * 0.15);

    // Stylized silhouette portrait frame so Mirror and Filter differences are obvious.
    p.setBrush(QColor(255, 255, 255, 36));
    p.drawRoundedRect(QRectF(w * 0.34, h * 0.16, w * 0.32, h * 0.68), w * 0.04, w * 0.04);

    p.setBrush(QColor(245, 247, 250, 225));
    // Head + shoulders icon (slightly asymmetric accent pin on left shoulder for Mirror visibility).
    p.drawEllipse(QPointF(w * 0.50, h * 0.42), w * 0.085, w * 0.085);
    p.drawPie(QRectF(w * 0.36, h * 0.54, w * 0.28, h * 0.30), 0, 180 * 16);

    p.setBrush(QColor("#ff453a"));
    p.drawEllipse(QPointF(w * 0.42, h * 0.64), w * 0.018, w * 0.018);

    // Camera viewfinder corner brackets.
    p.setPen(QPen(QColor(255, 255, 255, 160), std::max(2.0, w / 320.0)));
    const double m = w * 0.06;
    const double c = w * 0.045;
    p.drawLine(QPointF(m, m), QPointF(m + c, m));
    p.drawLine(QPointF(m, m), QPointF(m, m + c));
    p.drawLine(QPointF(w - m, m), QPointF(w - m - c, m));
    p.drawLine(QPointF(w - m, m), QPointF(w - m, m + c));
    p.drawLine(QPointF(m, h - m), QPointF(m + c, h - m));
    p.drawLine(QPointF(m, h - m), QPointF(m, h - m - c));
    p.drawLine(QPointF(w - m, h - m), QPointF(w - m - c, h - m));
    p.drawLine(QPointF(w - m, h - m), QPointF(w - m, h - m - c));

    p.end();
    return img;
}

QImage Backend::applyFilter(const QImage &src, int filterIndex) {
    if (filterIndex <= 0 || src.isNull())
        return src;
    QImage out = src.convertToFormat(QImage::Format_ARGB32);
    const int w = out.width();
    const int h = out.height();
    const double cx = w * 0.5;
    const double cy = h * 0.5;
    const double maxDist = std::hypot(cx, cy);

    for (int y = 0; y < h; ++y) {
        QRgb *row = reinterpret_cast<QRgb *>(out.scanLine(y));
        for (int x = 0; x < w; ++x) {
            const QRgb px = row[x];
            double r = qRed(px);
            double g = qGreen(px);
            double b = qBlue(px);
            const int a = qAlpha(px);

            if (filterIndex == 1) {
                // Mono: high-contrast luminance.
                double luma = 0.299 * r + 0.587 * g + 0.114 * b;
                luma = (luma - 128.0) * 1.18 + 128.0;
                r = g = b = luma;
            } else if (filterIndex == 2) {
                // Sepia: warm classic tone matrix.
                const double nr = 0.393 * r + 0.769 * g + 0.189 * b;
                const double ng = 0.349 * r + 0.686 * g + 0.168 * b;
                const double nb = 0.272 * r + 0.534 * g + 0.131 * b;
                r = nr; g = ng; b = nb;
            } else if (filterIndex == 3) {
                // Vivid: punchy saturation & contrast.
                const double luma = 0.299 * r + 0.587 * g + 0.114 * b;
                r = (luma + (r - luma) * 1.42 - 128.0) * 1.12 + 128.0;
                g = (luma + (g - luma) * 1.42 - 128.0) * 1.12 + 128.0;
                b = (luma + (b - luma) * 1.42 - 128.0) * 1.12 + 128.0;
            } else if (filterIndex == 4) {
                // Cool: crisp cyan-blue shift.
                r = r * 0.86;
                g = g * 1.02 + 6.0;
                b = b * 1.18 + 14.0;
            } else if (filterIndex == 5) {
                // Vintage: faded warm shadow lift + soft vignette.
                const double dist = std::hypot(x - cx, y - cy) / std::max(1.0, maxDist);
                const double vig = std::clamp(1.0 - std::pow(dist, 2.2) * 0.48, 0.45, 1.0);
                r = (r * 0.96 + 22.0) * vig;
                g = (g * 0.90 + 16.0) * vig;
                b = (b * 0.76 + 18.0) * vig;
            }

            row[x] = qRgba(clampByte(r), clampByte(g), clampByte(b), a);
        }
    }
    return out;
}

QImage Backend::renderPreviewImage(int filterIndex, bool thumb) const {
    QImage base = m_sourcePreviewImage;
    if (m_mirror)
        base = base.flipped(Qt::Horizontal);
    if (thumb)
        base = base.scaled(160, 106, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
    return applyFilter(base, filterIndex);
}

void Backend::triggerShutter() {
    if (isCountingDown()) {
        cancelCountdown();
        return;
    }
    if (m_captureMode == 1 && m_isRecording) {
        emit toggleVideoRecordRequested(false, QString());
        setRecordingState(false);
        return;
    }
    if (viewingSavedItem())
        backToCamera();

    if (m_captureMode == 1 && !liveCameraEnabled()) {
        setStatus(tr("Video recording requires a live camera"), true);
        return;
    }

    if (m_countdownEnabled) {
        m_countdownValue = 3;
        emit countdownChanged();
        m_countdownTimer.start();
    } else {
        finishCountdown();
    }
}

void Backend::cancelCountdown() {
    if (!isCountingDown())
        return;
    m_countdownTimer.stop();
    m_countdownValue = 0;
    emit countdownChanged();
}

void Backend::onCountdownTick() {
    if (m_countdownValue > 1) {
        --m_countdownValue;
        emit countdownChanged();
        return;
    }
    m_countdownTimer.stop();
    m_countdownValue = 0;
    emit countdownChanged();
    finishCountdown();
}

void Backend::finishCountdown() {
    if (m_captureMode == 1) {
        if (liveCameraEnabled()) {
            const QString target = nextVideoPath();
            setRecordingState(true);
            emit toggleVideoRecordRequested(true, target);
        } else {
            setStatus(tr("Video recording requires a live camera"), true);
        }
        return;
    }

    if (m_flashEnabled)
        emit flashRequested();

    if (liveCameraEnabled()) {
        emit capturePhotoRequested(nextPhotoPath());
    } else if (m_testPreviewMode || !hasCamera()) {
        captureTestFrame();
    } else {
        setStatus(tr("Camera unavailable — enable Test Preview or import a photo"), true);
    }
}

void Backend::setRecordingState(bool recording) {
    if (m_isRecording == recording)
        return;
    m_isRecording = recording;
    if (recording) {
        m_recordingSeconds = 0;
        m_recordTimer.start();
        setStatus(tr("Recording video"));
    } else {
        m_recordTimer.stop();
        refreshLibrary();
        setStatus(tr("Video saved"));
    }
    emit recordingChanged();
}

void Backend::onRecordingTick() {
    ++m_recordingSeconds;
    emit recordingChanged();
}

QString Backend::buildUniquePath(const QString &extension) const {
    QDir().mkpath(m_libraryPath);
    const QString base = "Photo Booth " + QDateTime::currentDateTime().toString("yyyy-MM-dd HH.mm.ss");
    QString candidate = m_libraryPath + "/" + base + "." + extension;
    int suffix = 2;
    while (QFileInfo::exists(candidate) && suffix < 1000) {
        candidate = m_libraryPath + "/" + base + " " + QString::number(suffix) + "." + extension;
        ++suffix;
    }
    return candidate;
}

QString Backend::nextPhotoPath() const {
    return buildUniquePath("jpg");
}

QString Backend::nextVideoPath() const {
    return buildUniquePath("mp4");
}

bool Backend::writeFilteredJpeg(const QImage &image, const QString &path) {
    if (image.isNull())
        return false;
    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile out(path);
    out.setDirectWriteFallback(false);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    if (!image.save(&out, "JPG", 92))
        return false;
    return out.commit();
}

bool Backend::saveSnapshotImage(const QImage &image) {
    if (image.isNull()) {
        setStatus(tr("Failed to capture photo"), true);
        return false;
    }
    QImage processed = m_mirror ? image.flipped(Qt::Horizontal) : image;
    processed = applyFilter(processed, m_activeFilter);
    const QString path = nextPhotoPath();
    if (!writeFilteredJpeg(processed, path)) {
        setStatus(tr("Failed to save photo"), true);
        return false;
    }
    refreshLibrary();
    setStatus(tr("Photo saved"));
    return true;
}

bool Backend::finalizeCapturedPhoto(const QString &tempPath) {
    QImage img(tempPath);
    if (img.isNull()) {
        setStatus(tr("Failed to read captured photo"), true);
        return false;
    }
    QImage processed = m_mirror ? img.flipped(Qt::Horizontal) : img;
    processed = applyFilter(processed, m_activeFilter);
    if (!writeFilteredJpeg(processed, tempPath)) {
        setStatus(tr("Failed to apply filter to photo"), true);
        return false;
    }
    refreshLibrary();
    setStatus(tr("Photo saved"));
    return true;
}

bool Backend::captureTestFrame() {
    QImage rendered = renderPreviewImage(m_activeFilter, false);
    const QString path = nextPhotoPath();
    if (!writeFilteredJpeg(rendered, path)) {
        setStatus(tr("Failed to save photo"), true);
        return false;
    }
    refreshLibrary();
    setStatus(tr("Photo saved"));
    return true;
}

bool Backend::importPhotoFile(const QString &filePath) {
    QString path = filePath.trimmed();
    if (path.startsWith("file://"))
        path = QUrl(path).toLocalFile();
    if (path.startsWith("~/"))
        path = QDir::homePath() + path.mid(1);
    QImage img(path);
    if (img.isNull()) {
        setStatus(tr("Could not load image file"), true);
        return false;
    }
    m_sourcePreviewImage = img.scaled(1280, 960, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    m_testPreviewMode = true;
    ++m_previewVersion;
    emit cameraChanged();
    emit previewChanged();
    setStatus(tr("Loaded preview image"));
    return true;
}

void Backend::selectItem(int index) {
    if (index < 0 || index >= m_libraryItems.size())
        return;
    m_selectedItemIndex = index;
    emit selectionChanged();
}

void Backend::backToCamera() {
    if (m_selectedItemIndex == -1)
        return;
    m_selectedItemIndex = -1;
    emit selectionChanged();
}

bool Backend::deleteItem(const QString &path) {
    if (path.isEmpty() || !QFile::exists(path))
        return false;
    if (!QFile::remove(path)) {
        setStatus(tr("Could not delete file"), true);
        return false;
    }
    refreshLibrary();
    setStatus(tr("Item deleted"));
    return true;
}

void Backend::openItem(const QString &path) {
    if (path.isEmpty())
        return;
    QProcess::startDetached("xdg-open", {path});
}

void Backend::revealItem(const QString &path) {
    if (path.isEmpty())
        return;
    const QString parentDir = QFileInfo(path).absolutePath();
    if (!QStandardPaths::findExecutable("folio").isEmpty())
        QProcess::startDetached("folio", {parentDir});
    else
        QProcess::startDetached("xdg-open", {parentDir});
}

void Backend::openLibraryFolder() {
    QDir().mkpath(m_libraryPath);
    if (!QStandardPaths::findExecutable("folio").isEmpty())
        QProcess::startDetached("folio", {m_libraryPath});
    else
        QProcess::startDetached("xdg-open", {m_libraryPath});
}

void Backend::clearStatus() {
    if (m_statusMessage.isEmpty())
        return;
    m_statusMessage.clear();
    m_statusIsError = false;
    emit statusChanged();
}

void Backend::setStatus(const QString &message, bool isError) {
    m_statusMessage = message;
    m_statusIsError = isError;
    emit statusChanged();
}

void Backend::browseForPhoto() {
    if (m_portalBusy)
        return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        setStatus(tr("File portal unavailable — enter a path below"), true);
        return;
    }
    const QString token = "wacospb_" + QUuid::createUuid().toString(QUuid::Id128);
    QVariantMap options;
    options.insert("handle_token", token);
    QDBusMessage msg = QDBusMessage::createMethodCall(
        "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.FileChooser", "OpenFile");
    msg << QString() << tr("Import Preview Photo") << options;
    QDBusReply<QDBusObjectPath> reply = bus.call(msg);
    if (!reply.isValid()) {
        setStatus(tr("File portal unavailable — enter a path below"), true);
        return;
    }
    m_portalHandle = reply.value().path();
    m_portalBusy = true;
    bus.connect("org.freedesktop.portal.Desktop", m_portalHandle, "org.freedesktop.portal.Request",
                "Response", this, SLOT(onPortalResponse(uint, QVariantMap)));
}

void Backend::onPortalResponse(uint response, const QVariantMap &results) {
    if (!m_portalHandle.isEmpty()) {
        QDBusConnection::sessionBus().disconnect(
            "org.freedesktop.portal.Desktop", m_portalHandle, "org.freedesktop.portal.Request",
            "Response", this, SLOT(onPortalResponse(uint, QVariantMap)));
        m_portalHandle.clear();
    }
    m_portalBusy = false;
    if (response != 0)
        return;
    const QStringList uris = results.value("uris").toStringList();
    if (uris.isEmpty())
        return;
    const QString path = QUrl(uris.first()).toLocalFile();
    if (!path.isEmpty()) {
        importPhotoFile(path);
        emit photoImported(path);
    }
}
