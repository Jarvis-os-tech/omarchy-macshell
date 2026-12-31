#pragma once

#include <QImage>
#include <QQuickImageProvider>
#include <QString>

class Backend;

// Serves filtered studio test preview frames and filter thumbnail previews
// without writing temp files to disk.
class PreviewProvider : public QQuickImageProvider {
public:
    explicit PreviewProvider(Backend *backend);
    QImage requestImage(const QString &id, QSize *size, const QSize &requestedSize) override;

private:
    Backend *m_backend;
};
