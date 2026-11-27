#include "LinuxBacklight.hpp"

#include <QDir>
#include <QFile>
#include <QtMath>

namespace LinuxBacklight {

QString basePath()
{
    const QString env = qEnvironmentVariable("IVI_BACKLIGHT_PATH").trimmed();
    if (!env.isEmpty())
        return env;
    const QDir dir(QStringLiteral("/sys/class/backlight"));
    const QStringList entries = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    if (entries.isEmpty())
        return {};
    return dir.filePath(entries.first());
}

void apply(qreal brightness)
{
    const QString base = basePath();
    if (base.isEmpty())
        return;
    QFile maxFile(base + QStringLiteral("/max_brightness"));
    if (!maxFile.open(QIODevice::ReadOnly))
        return;
    bool ok = false;
    const int maxV = QString::fromUtf8(maxFile.readAll()).trimmed().toInt(&ok);
    if (!ok || maxV <= 0)
        return;
    const int value = qBound(1, qRound(brightness * maxV), maxV);
    QFile brightFile(base + QStringLiteral("/brightness"));
    if (!brightFile.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return;
    brightFile.write(QByteArray::number(value));
}

}
