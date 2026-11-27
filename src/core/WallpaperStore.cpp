#include "WallpaperStore.hpp"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSet>
#include <QSettings>
#include <QUrl>

namespace {

QString fileUrl(const QString &path)
{
    return QUrl::fromLocalFile(path).toString();
}

bool isImageSuffix(const QString &suffix)
{
    const QString s = suffix.toLower();
    return s == QStringLiteral("jpg") || s == QStringLiteral("jpeg") || s == QStringLiteral("png")
           || s == QStringLiteral("webp") || s == QStringLiteral("bmp") || s == QStringLiteral("gif");
}

}

WallpaperStore::WallpaperStore(QObject *parent)
    : QObject(parent)
{
    const QString root = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("wallpapers"));
    m_builtinDir = QDir(root).filePath(QStringLiteral("builtin"));
    m_userDir = QDir(root).filePath(QStringLiteral("user"));
    QDir().mkpath(m_userDir);
    reload();

    const QString saved = QSettings().value(QStringLiteral("wallpaper")).toString();
    if (!saved.isEmpty() && QFile::exists(saved))
        m_current = fileUrl(saved);
    else if (!m_items.isEmpty())
        m_current = m_items.first().toMap().value(QStringLiteral("path")).toString();
    refreshBackdrop();
}

QString WallpaperStore::current() const
{
    return m_current;
}

QVariantList WallpaperStore::items() const
{
    return m_items;
}

int WallpaperStore::customCount() const
{
    int n = 0;
    for (const QVariant &value : m_items) {
        if (value.toMap().value(QStringLiteral("custom")).toBool())
            ++n;
    }
    return n;
}

bool WallpaperStore::darkBackdrop() const
{
    return m_darkBackdrop;
}

void WallpaperStore::select(const QString &path)
{
    const QString local = QUrl(path).isLocalFile() ? QUrl(path).toLocalFile() : path;
    if (!QFile::exists(local))
        return;
    setCurrent(local);
}

QString WallpaperStore::picturesDir() const
{
    return QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("media/pictures"));
}

QVariantList WallpaperStore::pickableImages() const
{
    QVariantList list;
    QStringList roots = {
        picturesDir(),
        QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("media/inbox")),
    };
#ifndef Q_OS_WIN
    const QString user = QString::fromLocal8Bit(qgetenv("USER"));
    const QStringList mountBases = {
        QStringLiteral("/media/") + user,
        QStringLiteral("/run/media/") + user,
        QStringLiteral("/mnt"),
    };
    for (const QString &baseMount : mountBases) {
        QDir dir(baseMount);
        if (!dir.exists())
            continue;
        const auto mounts = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
        for (const QFileInfo &info : mounts)
            roots.push_back(info.absoluteFilePath());
    }
#endif
    QStringList filters = {
        QStringLiteral("*.jpg"),  QStringLiteral("*.jpeg"), QStringLiteral("*.png"),
        QStringLiteral("*.webp"), QStringLiteral("*.bmp"),  QStringLiteral("*.gif"),
        QStringLiteral("*.JPG"),  QStringLiteral("*.JPEG"), QStringLiteral("*.PNG"),
        QStringLiteral("*.WEBP"), QStringLiteral("*.BMP"),  QStringLiteral("*.GIF"),
    };
    QSet<QString> seen;
    auto addFile = [&](const QFileInfo &info) {
        if (!isImageSuffix(info.suffix()))
            return;
        const QString abs = info.absoluteFilePath();
        if (seen.contains(abs))
            return;
        seen.insert(abs);
        QVariantMap item;
        item.insert(QStringLiteral("name"), info.fileName());
        item.insert(QStringLiteral("path"), abs);
        item.insert(QStringLiteral("url"), fileUrl(abs));
        list.push_back(item);
    };
    const QString pictures = picturesDir();
    const QString inbox =
        QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("media/inbox"));
    for (const QString &root : roots) {
        if (!QDir(root).exists())
            continue;
        const bool shallow = (root == pictures || root == inbox);
        QDirIterator it(root, filters, QDir::Files,
                        shallow ? QDirIterator::NoIteratorFlags : QDirIterator::Subdirectories);
        int count = 0;
        while (it.hasNext() && count < 80) {
            it.next();
            addFile(it.fileInfo());
            ++count;
        }
    }
    return list;
}

bool WallpaperStore::importFrom(const QString &path)
{
    const QString local = QUrl(path).isLocalFile() ? QUrl(path).toLocalFile() : path;
    return copyIn(local);
}

bool WallpaperStore::removeCustom(const QString &path)
{
    const QString local = QUrl(path).isLocalFile() ? QUrl(path).toLocalFile() : path;
    const QFileInfo info(local);
    if (!info.exists() || !info.isFile())
        return false;
    const QString relative = QDir(m_userDir).relativeFilePath(info.absoluteFilePath());
    if (relative.startsWith(QLatin1String("..")) || QFileInfo(relative).isAbsolute())
        return false;
    if (!QFile::remove(info.absoluteFilePath()))
        return false;
    const bool wasCurrent = m_current == fileUrl(info.absoluteFilePath());
    reload();
    if (wasCurrent) {
        if (!m_items.isEmpty())
            setCurrent(QUrl(m_items.first().toMap().value(QStringLiteral("path")).toString()).toLocalFile());
        else {
            m_current.clear();
            QSettings().remove(QStringLiteral("wallpaper"));
            emit currentChanged();
            refreshBackdrop();
        }
    }
    return true;
}

bool WallpaperStore::imageIsDark(const QString &filePath)
{
    QImageReader reader(filePath);
    reader.setAutoTransform(true);
    reader.setScaledSize(QSize(64, 36));
    const QImage sample = reader.read().convertToFormat(QImage::Format_RGB32);
    if (sample.isNull())
        return true;
    qint64 sum = 0;
    int count = 0;
    const int y0 = sample.height() * 2 / 3;
    for (int y = y0; y < sample.height(); ++y) {
        const QRgb *line = reinterpret_cast<const QRgb *>(sample.constScanLine(y));
        for (int x = 0; x < sample.width(); ++x) {
            const QRgb c = line[x];
            sum += qRed(c) * 299 + qGreen(c) * 587 + qBlue(c) * 114;
            ++count;
        }
    }
    return count > 0 ? (sum / count) < 140000 : true;
}

void WallpaperStore::reload()
{
    QVariantList list;
    const QString catalogPath = QDir(m_builtinDir).filePath(QStringLiteral("catalog.json"));
    QFile catalogFile(catalogPath);
    if (catalogFile.open(QIODevice::ReadOnly)) {
        const QJsonArray array = QJsonDocument::fromJson(catalogFile.readAll()).array();
        for (const QJsonValue &value : array) {
            const QJsonObject obj = value.toObject();
            const QString filePath = QDir(m_builtinDir).filePath(obj.value(QStringLiteral("file")).toString());
            if (!QFile::exists(filePath))
                continue;
            QVariantMap item;
            item.insert(QStringLiteral("name"), obj.value(QStringLiteral("name")).toString());
            item.insert(QStringLiteral("path"), fileUrl(filePath));
            item.insert(QStringLiteral("custom"), false);
            item.insert(QStringLiteral("dark"), imageIsDark(filePath));
            list.push_back(item);
        }
    }

    const QFileInfoList customFiles = QDir(m_userDir).entryInfoList(
        {QStringLiteral("*.jpg"), QStringLiteral("*.jpeg"), QStringLiteral("*.png"), QStringLiteral("*.webp"),
         QStringLiteral("*.bmp"), QStringLiteral("*.gif")},
        QDir::Files, QDir::Time);
    int index = 1;
    for (const QFileInfo &info : customFiles) {
        if (index > kMaxCustom)
            break;
        QVariantMap item;
        item.insert(QStringLiteral("name"), QStringLiteral("自定义%1").arg(index++));
        item.insert(QStringLiteral("path"), fileUrl(info.absoluteFilePath()));
        item.insert(QStringLiteral("custom"), true);
        item.insert(QStringLiteral("dark"), imageIsDark(info.absoluteFilePath()));
        list.push_back(item);
    }

    m_items = list;
    emit itemsChanged();
}

void WallpaperStore::setCurrent(const QString &filePath)
{
    const QString url = fileUrl(filePath);
    QSettings s;
    s.remove(QStringLiteral("wallpaper"));
    s.setValue(QStringLiteral("wallpaper"), filePath);
    s.sync();
    if (url == m_current)
        return;
    m_current = url;
    emit currentChanged();
    refreshBackdrop();
}

void WallpaperStore::refreshBackdrop()
{
    const QString local = QUrl(m_current).isLocalFile() ? QUrl(m_current).toLocalFile() : m_current;
    const bool dark = imageIsDark(local);
    if (m_darkBackdrop == dark)
        return;
    m_darkBackdrop = dark;
    emit darkBackdropChanged();
}

bool WallpaperStore::copyIn(const QString &sourcePath)
{
    if (customCount() >= kMaxCustom)
        return false;
    const QString suffix = QFileInfo(sourcePath).suffix().toLower();
    if (!isImageSuffix(suffix))
        return false;
    if (!QFile::exists(sourcePath))
        return false;
    const QString dest = QDir(m_userDir).filePath(
        QStringLiteral("upload-%1.%2").arg(QDateTime::currentMSecsSinceEpoch()).arg(suffix));
    if (!QFile::copy(sourcePath, dest))
        return false;
    reload();
    return true;
}
