#pragma once

#include <atomic>

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariant>

class SystemState : public QObject {
    Q_OBJECT
    Q_PROPERTY(qreal brightness READ brightness WRITE setBrightness NOTIFY brightnessChanged)
    Q_PROPERTY(qreal volume READ volume WRITE setVolume NOTIFY volumeChanged)
    Q_PROPERTY(bool bluetooth READ bluetooth WRITE setBluetooth NOTIFY bluetoothChanged)
    Q_PROPERTY(bool wifi READ wifi WRITE setWifi NOTIFY wifiChanged)
    Q_PROPERTY(bool bluetoothLive READ bluetoothLive NOTIFY bluetoothLiveChanged)
    Q_PROPERTY(bool bluetoothConnected READ bluetoothConnected NOTIFY bluetoothConnectedChanged)
    Q_PROPERTY(bool wifiRadio READ wifiRadio NOTIFY wifiRadioChanged)
    Q_PROPERTY(QString wifiName READ wifiName NOTIFY wifiNameChanged)
    Q_PROPERTY(int wifiSignal READ wifiSignal NOTIFY wifiSignalChanged)
    Q_PROPERTY(bool wifiBusy READ wifiBusy NOTIFY wifiBusyChanged)
    Q_PROPERTY(QString wifiJoinStatus READ wifiJoinStatus NOTIFY wifiJoinStatusChanged)
    Q_PROPERTY(QString wifiSavedSsid READ wifiSavedSsid NOTIFY wifiCredsChanged)
    Q_PROPERTY(QString wifiSavedPassword READ wifiSavedPassword NOTIFY wifiCredsChanged)
    Q_PROPERTY(QVariantList wifiNetworks READ wifiNetworks NOTIFY wifiNetworksChanged)
    Q_PROPERTY(int battery READ battery NOTIFY batteryChanged)
    Q_PROPERTY(bool powerPlugged READ powerPlugged NOTIFY powerPluggedChanged)
    Q_PROPERTY(QString time READ time NOTIFY timeChanged)
    Q_PROPERTY(bool autoTheme READ autoTheme WRITE setAutoTheme NOTIFY autoThemeChanged)
    Q_PROPERTY(bool manualDark READ manualDark WRITE setManualDark NOTIFY manualDarkChanged)
    Q_PROPERTY(bool dark READ dark NOTIFY darkChanged)
    Q_PROPERTY(QString page READ page NOTIFY darkChanged)
    Q_PROPERTY(QString card READ card NOTIFY darkChanged)
    Q_PROPERTY(QString ink READ ink NOTIFY darkChanged)
    Q_PROPERTY(QString secondary READ secondary NOTIFY darkChanged)
    Q_PROPERTY(QString fill READ fill NOTIFY darkChanged)
    Q_PROPERTY(QString highlight READ highlight NOTIFY darkChanged)
    Q_PROPERTY(QString tint READ tint NOTIFY darkChanged)
    Q_PROPERTY(QString separator READ separator NOTIFY darkChanged)
    Q_PROPERTY(QString selected READ selected NOTIFY darkChanged)
    Q_PROPERTY(QString elevated READ elevated NOTIFY darkChanged)
    Q_PROPERTY(QString danger READ danger CONSTANT)
    Q_PROPERTY(QString success READ success CONSTANT)
    Q_PROPERTY(QString warning READ warning CONSTANT)
    Q_PROPERTY(bool developerMode READ developerMode WRITE setDeveloperMode NOTIFY developerModeChanged)
    Q_PROPERTY(bool weatherFxEnabled READ weatherFxEnabled WRITE setWeatherFxEnabled NOTIFY weatherFxEnabledChanged)
    Q_PROPERTY(int lockTimeout READ lockTimeout WRITE setLockTimeout NOTIFY lockTimeoutChanged)
    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
public:
    explicit SystemState(QObject *parent = nullptr);

    qreal brightness() const;
    void setBrightness(qreal value);
    qreal volume() const;
    void setVolume(qreal value);
    bool bluetooth() const;
    void setBluetooth(bool value);
    bool wifi() const;
    void setWifi(bool value);
    bool bluetoothLive() const;
    bool bluetoothConnected() const;
    bool wifiRadio() const;
    QString wifiName() const;
    int wifiSignal() const;
    bool wifiBusy() const;
    QString wifiJoinStatus() const;
    QString wifiSavedSsid() const;
    QString wifiSavedPassword() const;
    QVariantList wifiNetworks() const;
    int battery() const;
    bool powerPlugged() const;
    QString time() const;
    bool autoTheme() const;
    void setAutoTheme(bool value);
    bool manualDark() const;
    void setManualDark(bool value);
    bool dark() const;
    QString page() const;
    QString card() const;
    QString ink() const;
    QString secondary() const;
    QString fill() const;
    QString highlight() const;
    QString tint() const;
    QString separator() const;
    QString selected() const;
    QString elevated() const;
    QString danger() const;
    QString success() const;
    QString warning() const;
    bool developerMode() const;
    void setDeveloperMode(bool value);
    bool weatherFxEnabled() const;
    void setWeatherFxEnabled(bool value);
    int lockTimeout() const;
    void setLockTimeout(int minutes);
    QString appVersion() const;

    Q_INVOKABLE void unlockDeveloper();
    Q_INVOKABLE void connectWifi(const QString &ssid, const QString &password);
    Q_INVOKABLE void scanWifi();
    Q_INVOKABLE void syncNetworkTime();
    Q_INVOKABLE QVariant pref(const QString &key, const QVariant &fallback = QVariant()) const;
    Q_INVOKABLE void setPref(const QString &key, const QVariant &value);

signals:
    void brightnessChanged();
    void volumeChanged();
    void bluetoothChanged();
    void wifiChanged();
    void bluetoothLiveChanged();
    void bluetoothConnectedChanged();
    void wifiRadioChanged();
    void wifiNameChanged();
    void wifiSignalChanged();
    void wifiBusyChanged();
    void wifiJoinStatusChanged();
    void wifiCredsChanged();
    void wifiNetworksChanged();
    void batteryChanged();
    void powerPluggedChanged();
    void timeChanged();
    void autoThemeChanged();
    void manualDarkChanged();
    void darkChanged();
    void developerModeChanged();
    void weatherFxEnabledChanged();
    void lockTimeoutChanged();

private slots:
    void updateTime();
    void applyLinkResults(int battery, bool powerPlugged, const QString &name, int signal, bool wifiRadio,
                          bool btLive, bool btConnected);
    void finishWifiJoin(bool ok, const QString &detail);
    void applyWifiNetworks(const QVariantList &networks);

private:
    void refreshLink();
    void refreshDark();
    bool nightNow() const;
    void setWifiJoinStatus(const QString &text);
    void maybeWifiReconnect();

    qreal m_brightness = 0.85;
    qreal m_volume = 0.5;
    bool m_bluetooth = true;
    bool m_wifi = true;
    bool m_bluetoothLive = false;
    bool m_bluetoothConnected = false;
    bool m_wifiRadio = false;
    bool m_wifiBusy = false;
    QString m_wifiName;
    int m_wifiSignal = 0;
    QString m_wifiJoinStatus;
    QString m_wifiSavedSsid;
    QString m_wifiSavedPassword;
    QVariantList m_wifiNetworks;
    int m_battery = -1;
    bool m_powerPlugged = true;
    std::atomic<bool> m_wifiJoinBusy{false};
    std::atomic<bool> m_wifiScanBusy{false};
    std::atomic<bool> m_timeSyncBusy{false};
    qint64 m_lastTimeSyncMs = 0;
    QString m_time;
    bool m_autoTheme = true;
    bool m_manualDark = false;
    bool m_dark = false;
    bool m_developerMode = false;
    bool m_weatherFxEnabled = false;
    int m_lockTimeout = 5;
    int m_devTaps = 0;
    QTimer m_timer;
    QTimer m_linkTimer;
    std::atomic<bool> m_linkBusy{false};
    qint64 m_lastWifiReconnectMs = 0;
    int m_wifiReconnectFailCount = 0;
};
