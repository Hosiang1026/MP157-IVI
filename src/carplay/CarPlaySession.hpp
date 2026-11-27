#pragma once

#include "AirPlayIdentity.hpp"
#include "AirPlayServer.hpp"
#include "BonjourAdvertiser.hpp"
#include "LocalMfiAuth.hpp"

#include <QImage>
#include <QObject>
#include <QString>
#include <QThread>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

#include <atomic>

class CarPlaySession : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(QString detail READ detail NOTIFY detailChanged)
    Q_PROPERTY(bool identityReady READ identityReady NOTIFY identityReadyChanged)
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool canStart READ canStart NOTIFY canStartChanged)
    Q_PROPERTY(int linkMode READ linkMode WRITE setLinkMode NOTIFY linkModeChanged)
    Q_PROPERTY(bool wifiConnected READ wifiConnected NOTIFY wifiChanged)
    Q_PROPERTY(QString wifiSsid READ wifiSsid NOTIFY wifiChanged)
    Q_PROPERTY(QString wifiIpv4 READ wifiIpv4 NOTIFY wifiChanged)
    Q_PROPERTY(QString wifiPassword READ wifiPassword WRITE setWifiPassword NOTIFY wifiChanged)
    Q_PROPERTY(bool bluetoothConnected READ bluetoothConnected NOTIFY bluetoothChanged)
    Q_PROPERTY(QString bluetoothAddress READ bluetoothAddress NOTIFY bluetoothChanged)
    Q_PROPERTY(QString bluetoothName READ bluetoothName NOTIFY bluetoothChanged)
    Q_PROPERTY(bool usbPhoneConnected READ usbPhoneConnected NOTIFY usbChanged)
    Q_PROPERTY(QString usbPhoneLabel READ usbPhoneLabel NOTIFY usbChanged)
    Q_PROPERTY(QVariantList wifiNetworks READ wifiNetworks NOTIFY wifiNetworksChanged)
    Q_PROPERTY(QVariantList bluetoothDevices READ bluetoothDevices NOTIFY bluetoothDevicesChanged)
    Q_PROPERTY(bool bluetoothScanning READ bluetoothScanning NOTIFY bluetoothScanningChanged)
    Q_PROPERTY(bool softApMode READ softApMode NOTIFY wifiChanged)
    Q_PROPERTY(QImage videoFrame READ videoFrame NOTIFY videoFrameChanged)
    Q_PROPERTY(bool hasVideo READ hasVideo NOTIFY videoFrameChanged)
    Q_PROPERTY(int displayWidth READ displayWidth NOTIFY displaySizeChanged)
    Q_PROPERTY(int displayHeight READ displayHeight NOTIFY displaySizeChanged)
    Q_PROPERTY(int safeAreaTop READ safeAreaTop NOTIFY safeAreaChanged)
    Q_PROPERTY(int safeAreaBottom READ safeAreaBottom NOTIFY safeAreaChanged)
    Q_PROPERTY(int safeAreaLeft READ safeAreaLeft NOTIFY safeAreaChanged)
    Q_PROPERTY(int safeAreaRight READ safeAreaRight NOTIFY safeAreaChanged)
    Q_PROPERTY(bool nightMode READ nightMode WRITE setNightMode NOTIFY nightModeChanged)
    Q_PROPERTY(QString connectionLog READ connectionLog NOTIFY connectionLogChanged)
public:
    explicit CarPlaySession(QObject *parent = nullptr);
    ~CarPlaySession() override;

    void applySensors(const QVariantMap &sensors);

    QString status() const;
    QString detail() const;
    bool identityReady() const;
    bool running() const;
    bool canStart() const;
    int linkMode() const;
    void setLinkMode(int mode);
    bool wifiConnected() const;
    QString wifiSsid() const;
    QString wifiIpv4() const;
    QString wifiPassword() const;
    void setWifiPassword(const QString &password);
    bool bluetoothConnected() const;
    QString bluetoothAddress() const;
    QString bluetoothName() const;
    bool usbPhoneConnected() const;
    QString usbPhoneLabel() const;
    QVariantList wifiNetworks() const;
    QVariantList bluetoothDevices() const;
    bool bluetoothScanning() const;
    bool softApMode() const;
    QImage videoFrame() const;
    bool hasVideo() const;
    int displayWidth() const;
    int displayHeight() const;
    int safeAreaTop() const;
    int safeAreaBottom() const;
    int safeAreaLeft() const;
    int safeAreaRight() const;
    bool nightMode() const;
    void setNightMode(bool night);
    QString connectionLog() const;
    void appendConnectionLog(const QString &line);

    Q_INVOKABLE void reloadIdentity();
    Q_INVOKABLE void clearConnectionLog();
    Q_INVOKABLE void refreshWifi();
    Q_INVOKABLE void refreshBluetooth();
    Q_INVOKABLE void refreshUsb();
    Q_INVOKABLE void scanWifiNetworks();
    Q_INVOKABLE void scanBluetooth(int timeoutMs = 12000);
    Q_INVOKABLE void selectWifi(const QString &ssid);
    Q_INVOKABLE bool connectWifi(const QString &ssid, const QString &password);
    Q_INVOKABLE void selectBluetooth(const QString &address, const QString &name);
    Q_INVOKABLE bool pairBluetooth(const QString &address);
    Q_INVOKABLE void setDisplaySize(int width, int height);
    Q_INVOKABLE void setSafeAreaInsets(int top, int bottom, int left, int right);
    Q_INVOKABLE void sendTouch(double xNorm, double yNorm, bool down);
    Q_INVOKABLE bool sendHardKey(const QString &key, bool down = true);
    Q_INVOKABLE bool sendLocationNow();
    Q_INVOKABLE void start();
    Q_INVOKABLE void reconnectLast();
    Q_INVOKABLE void stop();

signals:
    void statusChanged();
    void detailChanged();
    void identityReadyChanged();
    void runningChanged();
    void canStartChanged();
    void linkModeChanged();
    void wifiChanged();
    void bluetoothChanged();
    void usbChanged();
    void wifiNetworksChanged();
    void bluetoothDevicesChanged();
    void bluetoothScanningChanged();
    void videoFrameChanged();
    void displaySizeChanged();
    void safeAreaChanged();
    void nightModeChanged();
    void connectionLogChanged();
    void hostUiRequested();
    void remoteNowPlaying(const QString &title, const QString &artist, bool playing, int positionSec,
                          int durationSec);
    void remoteNavigation(bool active, const QString &text, const QString &turn, int speedLimit, int etaMin,
                          const QString &destination);
    void remoteTelephony(bool active, bool ringing, const QString &name, const QString &number);
    void remoteNotification(const QString &appName, const QString &title, const QString &body);
    void remotesCleared();

private:
    void setStatus(const QString &status);
    void setDetail(const QString &detail);
    void setRunning(bool running);
    void loadSettings();
    void saveSettings() const;
    void rememberPhoneIp(const QString &ip);
    void clearPhoneIp();
    void beginWireless();
    void beginWired();
    void stopInternal();
    void recoverStaleRunning();
    void emitCanStart();
    QString wiredAdvertiseIpv4() const;

    LocalMfiAuth m_mfi;
    QVariantMap m_sensors;
    AirPlayIdentity m_airPlayIdentity;
    AirPlayServer m_airPlay;
    BonjourAdvertiser m_bonjour;
    QThread *m_btThread = nullptr;
    QTimer m_airPlayWatchdog;
    QTimer m_airPlayNudge;
    QTimer m_usbTimer;
    std::atomic_bool m_airPlayUp{false};

    QString m_status;
    QString m_detail;
    QString m_wifiSsid;
    QString m_wifiIpv4;
    QString m_wifiPassword;
    QString m_lastPhoneIp;
    QString m_bluetoothAddress;
    QString m_bluetoothName;
    QString m_usbPhoneLabel;
    QString m_deviceId;
    QVariantList m_wifiNetworks;
    QVariantList m_bluetoothDevices;
    int m_linkMode = 0;
    bool m_wifiConnected = false;
    bool m_bluetoothPaired = false;
    bool m_bluetoothConnected = false;
    bool m_bluetoothScanning = false;
    bool m_usbPhoneConnected = false;
    std::atomic_bool m_wifiRefreshing{false};
    std::atomic_bool m_btRefreshing{false};
    bool m_running = false;
    bool m_nightMode = false;
    QStringList m_connectionLog;
};
