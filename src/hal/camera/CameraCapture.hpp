#pragma once

#include <QImage>
#include <QString>
#include <QStringList>

#include <atomic>
#include <functional>

namespace CameraCapture {

QStringList listDevices();
bool run(const QString &device, std::atomic_bool &stop,
         const std::function<void(const QImage &)> &onFrame,
         const std::function<void(const QString &)> &onStatus,
         bool *demoModeFlag = nullptr);

}
