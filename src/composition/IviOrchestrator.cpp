#include "IviOrchestrator.hpp"

#include "AndroidAutoSession.hpp"
#include "AudioFocus.hpp"
#include "BluetoothMediaHub.hpp"
#include "CallSession.hpp"
#include "CameraService.hpp"
#include "CarPlaySession.hpp"
#include "FileBrowser.hpp"
#include "GpsSource.hpp"
#include "MapTiles.hpp"
#include "MediaSession.hpp"
#include "NavSession.hpp"
#include "NotificationSession.hpp"
#include "SystemState.hpp"
#include "VehicleState.hpp"
#include "WeatherService.hpp"

#include <QObject>
#include <QVariantMap>

namespace {

QVariantMap buildSensorMap(const GpsSource &gps, const VehicleState &vehicle, bool night)
{
    QVariantMap map;
    map.insert(QStringLiteral("night"), night);
    map.insert(QStringLiteral("speedKmh"), vehicle.speed());
    map.insert(QStringLiteral("gear"), vehicle.gear());
    map.insert(QStringLiteral("odometer"), vehicle.odometer());
    map.insert(QStringLiteral("trip"), vehicle.trip());
    if (gps.hasFix()) {
        map.insert(QStringLiteral("latitude"), gps.latitude());
        map.insert(QStringLiteral("longitude"), gps.longitude());
        map.insert(QStringLiteral("altitude"), gps.altitude());
        map.insert(QStringLiteral("course"), gps.course());
        map.insert(QStringLiteral("accuracy"), gps.accuracy());
        map.insert(QStringLiteral("gpsSpeedMps"), gps.speedMps());
        map.insert(QStringLiteral("hasFix"), true);
    } else {
        map.insert(QStringLiteral("hasFix"), false);
    }
    return map;
}

} // namespace

void IviOrchestrator::wireBluetoothMedia(BluetoothMediaHub &btMedia, MediaSession &media)
{
    QObject::connect(&btMedia, &BluetoothMediaHub::activeChanged, &media, [&] {
        media.setBluetoothSource(btMedia.activeName(), !btMedia.activeAddress().isEmpty());
    });
    media.setBluetoothSource(btMedia.activeName(), !btMedia.activeAddress().isEmpty());
}

void IviOrchestrator::wireGps(GpsSource &gps, WeatherService &weather, MapTiles &mapTiles, NavSession &nav)
{
    weather.setGpsSource(&gps);
    mapTiles.setGpsSource(&gps);
    nav.setGpsSource(&gps);
}

void IviOrchestrator::wireWeatherNetwork(SystemState &system, WeatherService &weather)
{
    QObject::connect(&system, &SystemState::wifiNameChanged, &weather, [&] {
        if (system.wifiName().isEmpty())
            return;
        weather.refresh();
    });
    if (!system.wifiName().isEmpty())
        weather.refresh();
}

void IviOrchestrator::wireCarPlayRemotes(CarPlaySession &carPlay, MediaSession &media, NavSession &nav,
                                         CallSession &call, NotificationSession &notifications)
{
    QObject::connect(&carPlay, &CarPlaySession::remoteNowPlaying, &media,
                     [&](const QString &title, const QString &artist, bool playing, int positionSec,
                         int durationSec) {
                         media.applyRemoteNowPlaying(title, artist, playing, positionSec, durationSec);
                     });
    QObject::connect(&carPlay, &CarPlaySession::remoteNavigation, &nav,
                     [&](bool active, const QString &text, const QString &turn, int speedLimit, int etaMin,
                         const QString &destination) {
                         nav.applyRemote(active, text, turn, speedLimit, etaMin, destination);
                     });
    QObject::connect(&carPlay, &CarPlaySession::remoteTelephony, &call,
                     [&](bool active, bool ringing, const QString &name, const QString &number) {
                         call.applyRemote(active, ringing, name, number);
                     });
    QObject::connect(&carPlay, &CarPlaySession::remoteNotification, &notifications,
                     [&](const QString &appName, const QString &title, const QString &body) {
                         notifications.applyRemote(appName, title, body);
                     });
    QObject::connect(&carPlay, &CarPlaySession::remotesCleared, &media, [&] {
        media.clearRemoteNowPlaying();
        nav.applyRemote(false, {}, {}, 0, 0, {});
        call.applyRemote(false, false, {}, {});
    });
}

void IviOrchestrator::wireCarPlaySensors(CarPlaySession &carPlay, GpsSource &gps, VehicleState &vehicle)
{
    const auto push = [&] {
        carPlay.applySensors(buildSensorMap(gps, vehicle, false));
    };
    QObject::connect(&gps, &GpsSource::positionUpdated, &carPlay, push);
    QObject::connect(&vehicle, &VehicleState::changed, &carPlay, push);
    push();
}

void IviOrchestrator::wireAndroidAutoSensors(AndroidAutoSession &androidAuto, GpsSource &gps, VehicleState &vehicle,
                                             SystemState &system)
{
    const auto push = [&] {
        androidAuto.applySensors(buildSensorMap(gps, vehicle, system.dark()));
    };
    QObject::connect(&gps, &GpsSource::positionUpdated, &androidAuto, push);
    QObject::connect(&vehicle, &VehicleState::changed, &androidAuto, push);
    QObject::connect(&system, &SystemState::darkChanged, &androidAuto, push);
    push();
}

void IviOrchestrator::wireProjection(CarPlaySession &carPlay, AndroidAutoSession &androidAuto, AudioFocus &audio,
                                     BluetoothMediaHub &btMedia)
{
    QObject::connect(&carPlay, &CarPlaySession::runningChanged, &androidAuto, [&] {
        if (carPlay.running() && androidAuto.running())
            androidAuto.stop();
    });
    QObject::connect(&androidAuto, &AndroidAutoSession::runningChanged, &carPlay, [&] {
        if (androidAuto.running() && carPlay.running())
            carPlay.stop();
    });
    const auto syncProjectionFocus = [&] {
        if (carPlay.running())
            audio.request(QStringLiteral("carplay"), audio.projectionPriority());
        else
            audio.release(QStringLiteral("carplay"));
        if (androidAuto.running())
            audio.request(QStringLiteral("androidauto"), audio.projectionPriority());
        else
            audio.release(QStringLiteral("androidauto"));
        if (carPlay.running() || androidAuto.running())
            btMedia.clearActive();
    };
    QObject::connect(&carPlay, &CarPlaySession::runningChanged, &audio, syncProjectionFocus);
    QObject::connect(&androidAuto, &AndroidAutoSession::runningChanged, &audio, syncProjectionFocus);
}

void IviOrchestrator::wireReverseCamera(VehicleState &vehicle, CameraService &camera)
{
    QObject::connect(&vehicle, &VehicleState::changed, &camera, [&] {
        camera.setReverseGear(vehicle.gear() == QLatin1String("R"));
    });
    camera.setReverseGear(vehicle.gear() == QLatin1String("R"));
}

void IviOrchestrator::wireFileBrowser(FileBrowser &files, MediaSession &media)
{
    QObject::connect(&files, &FileBrowser::mediaRescanRequested, &media, [&] {
        media.rescan();
    });
    QObject::connect(&files, &FileBrowser::audioOpenRequested, &media, [&](const QString &path) {
        media.rescan();
        media.playFile(path);
    });
}
