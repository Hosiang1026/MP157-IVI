#include "CameraService.hpp"

#include "CameraCapture.hpp"

#include <QBuffer>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFileInfo>
#include <QPainter>
#include <QPainterPath>
#include <QSettings>
#include <QThread>
#include <QThreadPool>
#include <QtMath>


namespace {

void writeFourcc(QIODevice *dev, const char *fcc)
{
    dev->write(fcc, 4);
}

void writeU32(QIODevice *dev, quint32 v)
{
    char b[4] = {char(v & 0xff), char((v >> 8) & 0xff), char((v >> 16) & 0xff), char((v >> 24) & 0xff)};
    dev->write(b, 4);
}

void writeU16(QIODevice *dev, quint16 v)
{
    char b[2] = {char(v & 0xff), char((v >> 8) & 0xff)};
    dev->write(b, 2);
}

}

CameraService::CameraService(QObject *parent)
    : QObject(parent)
{
    m_recordTick.setInterval(1000);
    connect(&m_recordTick, &QTimer::timeout, this, [this] {
        if (!m_recording.load())
            return;
        ++m_recordSeconds;
        emit stateChanged();
    });
    QSettings s;
    m_deviceName = s.value(QStringLiteral("camera/device")).toString();
    const QString envCam = qEnvironmentVariable("IVI_CAMERA_DEVICE").trimmed();
    if (!envCam.isEmpty())
        m_deviceName = envCam;
    refreshDevices();
}

CameraService::~CameraService()
{
    stopRecording();
    m_holders.clear();
    stopCapture();
    while (m_workerBusy.load())
        QThread::msleep(10);
}

bool CameraService::hasFrame() const
{
    QMutexLocker lock(&m_frameMutex);
    return !m_frame.isNull();
}

QImage CameraService::currentFrame() const
{
    QMutexLocker lock(&m_frameMutex);
    return m_frame;
}

void CameraService::refreshDevices()
{
    m_devices = CameraCapture::listDevices();
    const QString envCam = qEnvironmentVariable("IVI_CAMERA_DEVICE").trimmed();
    if (!envCam.isEmpty())
        m_deviceName = envCam;
    else if (m_deviceName.isEmpty() && !m_devices.isEmpty())
        m_deviceName = m_devices.first();
    emit devicesChanged();
    emit stateChanged();
}

void CameraService::setDevice(const QString &name)
{
    if (name == m_deviceName)
        return;
    m_deviceName = name;
    QSettings s;
    s.setValue(QStringLiteral("camera/device"), m_deviceName);
    emit stateChanged();
    if (m_active.load()) {
        stopCapture();
        ensureRunning();
    }
}

void CameraService::acquire(const QString &holder)
{
    if (holder.isEmpty())
        return;
    if (!m_holders.contains(holder))
        m_holders.append(holder);
    ensureRunning();
    emit stateChanged();
}

void CameraService::release(const QString &holder)
{
    m_holders.removeAll(holder);
    if (m_holders.isEmpty()) {
        if (m_recording.load())
            stopRecording();
        stopCapture();
    }
    emit stateChanged();
}

void CameraService::dismissReverse()
{
    m_reverseDismissed = true;
    release(QStringLiteral("reverse"));
}

void CameraService::setReverseGear(bool reverse)
{
    if (reverse) {
        if (!m_reverseDismissed)
            acquire(QStringLiteral("reverse"));
    } else {
        m_reverseDismissed = false;
        release(QStringLiteral("reverse"));
    }
}

void CameraService::ensureRunning()
{
    if (m_holders.isEmpty() || m_workerBusy.load())
        return;
    m_stop.store(false);
    m_active.store(true);
    m_demoMode = false;
    setStatus(QStringLiteral("启动中…"));
    const QString device = m_deviceName;
    m_workerBusy.store(true);
    QThreadPool::globalInstance()->start([this, device] {
        const bool ok = CameraCapture::run(
            device, m_stop,
            [this](const QImage &img) { pushFrame(img); },
            [this](const QString &text) {
                QMetaObject::invokeMethod(this, [this, text] {
                    setStatus(text);
                    emit stateChanged();
                }, Qt::QueuedConnection);
            },
            &m_demoMode);
        if (!ok && !m_stop.load())
            demoLoop();
        m_active.store(false);
        m_workerBusy.store(false);
        QMetaObject::invokeMethod(this, [this] {
            if (m_holders.isEmpty())
                setStatus(QStringLiteral("已停止"));
            else
                ensureRunning();
            emit stateChanged();
        }, Qt::QueuedConnection);
    });
    emit stateChanged();
}

void CameraService::stopCapture()
{
    m_stop.store(true);
}

void CameraService::setStatus(const QString &text)
{
    if (m_status == text)
        return;
    m_status = text;
    emit stateChanged();
}

void CameraService::pushFrame(const QImage &img)
{
    {
        QMutexLocker lock(&m_frameMutex);
        m_frame = img;
    }
    if (m_recording.load()) {
        QMutexLocker lock(&m_recordMutex);
        writeRecordFrame(img);
    }
    emit frameChanged();
}

void CameraService::demoLoop()
{
    m_demoMode = true;
    QMetaObject::invokeMethod(this, [this] {
        setStatus(QStringLiteral("演示画面（未检测到摄像头）"));
        emit stateChanged();
    }, Qt::QueuedConnection);

    int t = 0;
    while (!m_stop.load()) {
        QImage img(640, 360, QImage::Format_RGB32);
        img.fill(QColor(18, 22, 28));
        QPainter p(&img);
        p.setRenderHint(QPainter::Antialiasing, true);
        for (int x = 0; x < 640; x += 40) {
            p.setPen(QColor(40, 48, 58));
            p.drawLine(x, 0, x, 360);
        }
        for (int y = 0; y < 360; y += 40) {
            p.setPen(QColor(40, 48, 58));
            p.drawLine(0, y, 640, y);
        }
        const qreal phase = t * 0.08;
        QPainterPath guide;
        guide.moveTo(80, 340);
        guide.lineTo(220 + 20 * qSin(phase), 120);
        guide.lineTo(420 - 20 * qSin(phase), 120);
        guide.lineTo(560, 340);
        p.setPen(QPen(QColor(255, 204, 0), 4));
        p.drawPath(guide);
        p.setPen(QPen(QColor(255, 59, 48), 3, Qt::DashLine));
        p.drawLine(320, 100, 320, 340);
        p.setPen(Qt::white);
        p.setFont(QFont(QStringLiteral("Sans Serif"), 22, QFont::Bold));
        p.drawText(QRect(0, 16, 640, 40), Qt::AlignHCenter, QStringLiteral("倒车影像 / 行车记录仪"));
        p.setFont(QFont(QStringLiteral("Sans Serif"), 12));
        p.setPen(QColor(160, 168, 180));
        p.drawText(QRect(0, 56, 640, 24), Qt::AlignHCenter, QStringLiteral("软件预览 · 接入摄像头后显示实况"));
        p.end();
        pushFrame(img.convertToFormat(QImage::Format_RGB888));
        ++t;
        QThread::msleep(40);
    }
}

QString CameraService::recordingsDir() const
{
    return QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("recordings"));
}

void CameraService::startRecording()
{
    if (m_recording.load())
        return;
    if (m_holders.isEmpty())
        acquire(QStringLiteral("record"));
    QDir().mkpath(recordingsDir());
    const QString name = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss")) + QStringLiteral(".avi");
    m_recordPath = QDir(recordingsDir()).filePath(name);
    {
        QMutexLocker lock(&m_recordMutex);
        delete m_aviFile;
        m_aviFile = new QFile(m_recordPath);
        if (!m_aviFile->open(QIODevice::WriteOnly)) {
            delete m_aviFile;
            m_aviFile = nullptr;
            setStatus(QStringLiteral("无法创建录像文件"));
            return;
        }
        m_aviIndex.clear();
        m_aviFrames = 0;
        m_aviW = 0;
        m_aviH = 0;

    writeFourcc(m_aviFile, "RIFF");
    writeU32(m_aviFile, 0);
    writeFourcc(m_aviFile, "AVI ");
    writeFourcc(m_aviFile, "LIST");
    writeU32(m_aviFile, 192);
    writeFourcc(m_aviFile, "hdrl");
    writeFourcc(m_aviFile, "avih");
    writeU32(m_aviFile, 56);
    writeU32(m_aviFile, 40000);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0x10);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 1);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 640);
    writeU32(m_aviFile, 360);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeFourcc(m_aviFile, "LIST");
    writeU32(m_aviFile, 116);
    writeFourcc(m_aviFile, "strl");
    writeFourcc(m_aviFile, "strh");
    writeU32(m_aviFile, 56);
    writeFourcc(m_aviFile, "vids");
    writeFourcc(m_aviFile, "MJPG");
    writeU32(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 1);
    writeU32(m_aviFile, 25);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0xffffffff);
    writeU32(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeFourcc(m_aviFile, "strf");
    writeU32(m_aviFile, 40);
    writeU32(m_aviFile, 40);
    writeU32(m_aviFile, 640);
    writeU32(m_aviFile, 360);
    writeU16(m_aviFile, 1);
    writeU16(m_aviFile, 24);
    writeFourcc(m_aviFile, "MJPG");
    writeU32(m_aviFile, 640 * 360 * 3);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeFourcc(m_aviFile, "LIST");
    m_aviMoviSizePos = m_aviFile->pos();
    writeU32(m_aviFile, 0);
    writeFourcc(m_aviFile, "movi");
    }

    m_recordSeconds = 0;
    m_recording.store(true);
    m_recordTick.start();
    setStatus(QStringLiteral("录像中…"));
    emit stateChanged();
}

void CameraService::writeRecordFrame(const QImage &img)
{
    if (!m_aviFile || !m_aviFile->isOpen() || img.isNull())
        return;
    QImage frame = img;
    if (m_aviW == 0) {
        m_aviW = frame.width() > 0 ? frame.width() : 640;
        m_aviH = frame.height() > 0 ? frame.height() : 360;
    } else if (frame.width() != m_aviW || frame.height() != m_aviH) {
        frame = frame.scaled(m_aviW, m_aviH, Qt::IgnoreAspectRatio, Qt::FastTransformation);
    }
    QByteArray jpeg;
    QBuffer buffer(&jpeg);
    buffer.open(QIODevice::WriteOnly);
    frame.save(&buffer, "JPEG", 80);
    if (jpeg.isEmpty())
        return;
    if (jpeg.size() & 1)
        jpeg.append(char(0));

    const qint64 chunkPos = m_aviFile->pos();
    writeFourcc(m_aviFile, "00dc");
    writeU32(m_aviFile, quint32(jpeg.size()));
    m_aviFile->write(jpeg);

    const quint32 off = quint32(chunkPos - (m_aviMoviSizePos + 4));
    char idx[16] = {'0', '0', 'd', 'c', 0x10, 0, 0, 0};
    idx[8] = char(off & 0xff);
    idx[9] = char((off >> 8) & 0xff);
    idx[10] = char((off >> 16) & 0xff);
    idx[11] = char((off >> 24) & 0xff);
    const quint32 sz = quint32(jpeg.size());
    idx[12] = char(sz & 0xff);
    idx[13] = char((sz >> 8) & 0xff);
    idx[14] = char((sz >> 16) & 0xff);
    idx[15] = char((sz >> 24) & 0xff);
    m_aviIndex.append(idx, 16);
    ++m_aviFrames;
}

void CameraService::finalizeAvi()
{
    if (!m_aviFile || !m_aviFile->isOpen())
        return;
    const qint64 moviEnd = m_aviFile->pos();
    m_aviFile->seek(m_aviMoviSizePos);
    writeU32(m_aviFile, quint32(moviEnd - m_aviMoviSizePos - 4));
    m_aviFile->seek(moviEnd);
    writeFourcc(m_aviFile, "idx1");
    writeU32(m_aviFile, quint32(m_aviIndex.size()));
    m_aviFile->write(m_aviIndex);
    const qint64 fileSize = m_aviFile->pos();
    m_aviFile->seek(4);
    writeU32(m_aviFile, quint32(fileSize - 8));

    const int w = m_aviW > 0 ? m_aviW : 640;
    const int h = m_aviH > 0 ? m_aviH : 360;
    m_aviFile->seek(32);
    writeU32(m_aviFile, 40000);
    writeU32(m_aviFile, quint32(w * h * 3));
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0x10);
    writeU32(m_aviFile, quint32(m_aviFrames));
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 1);
    writeU32(m_aviFile, quint32(w * h * 3));
    writeU32(m_aviFile, quint32(w));
    writeU32(m_aviFile, quint32(h));

    m_aviFile->seek(108);
    writeFourcc(m_aviFile, "vids");
    writeFourcc(m_aviFile, "MJPG");
    writeU32(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 1);
    writeU32(m_aviFile, 25);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, quint32(m_aviFrames));
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0xffffffff);
    writeU32(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, 0);
    writeU16(m_aviFile, quint16(w));
    writeU16(m_aviFile, quint16(h));

    m_aviFile->seek(172);
    writeU32(m_aviFile, 40);
    writeU32(m_aviFile, quint32(w));
    writeU32(m_aviFile, quint32(h));
    writeU16(m_aviFile, 1);
    writeU16(m_aviFile, 24);
    writeFourcc(m_aviFile, "MJPG");
    writeU32(m_aviFile, quint32(w * h * 3));
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    writeU32(m_aviFile, 0);
    m_aviFile->close();
}

void CameraService::stopRecording()
{
    if (!m_recording.exchange(false)) {
        if (m_holders.contains(QStringLiteral("record")))
            release(QStringLiteral("record"));
        return;
    }
    m_recordTick.stop();
    {
        QMutexLocker lock(&m_recordMutex);
        finalizeAvi();
        delete m_aviFile;
        m_aviFile = nullptr;
    }
    setStatus(QStringLiteral("已保存 %1").arg(QFileInfo(m_recordPath).fileName()));
    if (m_holders.contains(QStringLiteral("record")))
        release(QStringLiteral("record"));
    emit stateChanged();
}

QVariantList CameraService::listRecordings() const
{
    QVariantList out;
    QDir dir(recordingsDir());
    const auto files = dir.entryInfoList({QStringLiteral("*.avi")}, QDir::Files, QDir::Time);
    for (const QFileInfo &fi : files) {
        QVariantMap m;
        m.insert(QStringLiteral("name"), fi.fileName());
        m.insert(QStringLiteral("path"), fi.absoluteFilePath());
        m.insert(QStringLiteral("size"), fi.size());
        out.append(m);
    }
    return out;
}
