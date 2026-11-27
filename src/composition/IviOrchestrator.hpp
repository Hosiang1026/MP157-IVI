#pragma once

class AndroidAutoSession;
class AudioFocus;
class BluetoothMediaHub;
class CallSession;
class CameraService;
class CarPlaySession;
class FileBrowser;
class GpsSource;
class MapTiles;
class MediaSession;
class NavSession;
class NotificationSession;
class SystemState;
class VehicleState;
class WeatherService;

class IviOrchestrator {
public:
    static void wireBluetoothMedia(BluetoothMediaHub &btMedia, MediaSession &media);
    static void wireGps(GpsSource &gps, WeatherService &weather, MapTiles &mapTiles, NavSession &nav);
    static void wireWeatherNetwork(SystemState &system, WeatherService &weather);
    static void wireCarPlayRemotes(CarPlaySession &carPlay, MediaSession &media, NavSession &nav,
                                   CallSession &call, NotificationSession &notifications);
    static void wireCarPlaySensors(CarPlaySession &carPlay, GpsSource &gps, VehicleState &vehicle);
    static void wireAndroidAutoSensors(AndroidAutoSession &androidAuto, GpsSource &gps, VehicleState &vehicle,
                                       SystemState &system);
    static void wireProjection(CarPlaySession &carPlay, AndroidAutoSession &androidAuto, AudioFocus &audio,
                               BluetoothMediaHub &btMedia);
    static void wireReverseCamera(VehicleState &vehicle, CameraService &camera);
    static void wireFileBrowser(FileBrowser &files, MediaSession &media);
};
