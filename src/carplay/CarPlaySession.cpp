#include "CarPlaySession.hpp"

#include "BluetoothDevices.hpp"
#include "BluetoothRfcomm.hpp"
#include "ExistingWifi.hpp"
#include "Iap2LinkEngine.hpp"
#include "Iap2LinkSession.hpp"
#include "Iap2Protocol.hpp"
#include "Iap2WirelessBootstrap.hpp"
#include "UsbIapTransport.hpp"
#include "WifiAccessPoint.hpp"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QMetaObject>
#include <QAbstractSocket>
#include <QHostAddress>
#include <QNetworkInterface>
#include <QPointer>
#include <QProcess>
#include <QScreen>
#include <QSettings>
#include <QTextStream>
#include <QThread>
#include <QtConcurrent>
#include <QWindow>

namespace {

QPointer<CarPlaySession> g_carPlaySession;

QString localBluetoothMacFallback()
{
    const QString bt = BluetoothDevices::localAdapterAddress();
    if (bt.size() == 17)
        return bt;
    return QStringLiteral("02:00:00:00:00:01");
}

QString derivedAirPlayDeviceId(const AirPlayIdentity &identity)
{
    const QByteArray digest = QCryptographicHash::hash(identity.publicKey(), QCryptographicHash::Sha256);
    QByteArray mac = digest.left(6);
    if (mac.size() < 6)
        mac = QByteArray(6, char(0x02));
    mac[0] = char((quint8(mac[0]) & 0xfc) | 0x02);
    return QStringLiteral("%1:%2:%3:%4:%5:%6")
        .arg(quint8(mac[0]), 2, 16, QLatin1Char('0'))
        .arg(quint8(mac[1]), 2, 16, QLatin1Char('0'))
        .arg(quint8(mac[2]), 2, 16, QLatin1Char('0'))
        .arg(quint8(mac[3]), 2, 16, QLatin1Char('0'))
        .arg(quint8(mac[4]), 2, 16, QLatin1Char('0'))
        .arg(quint8(mac[5]), 2, 16, QLatin1Char('0'))
        .toUpper();
}

QString normalizeMac(QString value)
{
    value = value.trimmed().toUpper().replace(QLatin1Char('-'), QLatin1Char(':'));
    return value;
}

void carPlayLog(const QString &line)
{
    const QString stamped = QDateTime::currentDateTime().toString(QStringLiteral("hh:mm:ss.zzz"))
        + QLatin1Char(' ') + line;
    const QString path = QDir(QCoreApplication::applicationDirPath())
                             .filePath(QStringLiteral("carplay.log"));
    QFile file(path);
    if (file.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
        QTextStream out(&file);
        out << stamped << '\n';
    }
    if (g_carPlaySession)
        g_carPlaySession->appendConnectionLog(stamped);
}

} // namespace

CarPlaySession::CarPlaySession(QObject *parent)
    : QObject(parent)
    , m_status(QStringLiteral("未就绪"))
    , m_airPlayIdentity(AirPlayIdentity::loadOrCreate())
{
    g_carPlaySession = this;
    m_deviceId = derivedAirPlayDeviceId(m_airPlayIdentity);
    loadSettings();

    m_airPlayWatchdog.setSingleShot(true);
    m_airPlayWatchdog.setInterval(180000);
    connect(&m_airPlayWatchdog, &QTimer::timeout, this, [this] {
        if (!m_running)
            return;
        setStatus(QStringLiteral("等待手机 CarPlay"));
        setDetail(QStringLiteral("已发 StartSession，仍等 %1:7000；请解锁手机并保持同一 Wi‑Fi")
                      .arg(ExistingWifi::primaryIpv4()));
        carPlayLog(QStringLiteral("airplay first-tcp timeout keep listening"));
        // 不 stopInternal：保持 :7000 / 蓝牙，方便手机稍后连上
        m_airPlayWatchdog.start();
    });
    m_airPlayNudge.setInterval(2500);
    connect(&m_airPlayNudge, &QTimer::timeout, this, [this] {
        if (!m_running || m_airPlayUp.load()) {
            m_airPlayNudge.stop();
            return;
        }
        m_bonjour.browseNow();
    });

    connect(&m_airPlay, &AirPlayServer::listening, this, [this](quint16 port) {
        setDetail(QStringLiteral("AirPlay 监听 %1 · 等待蓝牙握手").arg(port));
        carPlayLog(QStringLiteral("airplay listening %1").arg(port));
    });
    connect(&m_airPlay, &AirPlayServer::clientConnected, this, [this](const QString &peer) {
        m_airPlayUp.store(true);
        m_airPlayWatchdog.stop();
        m_airPlayNudge.stop();
        rememberPhoneIp(peer);
        setStatus(QStringLiteral("AirPlay 已接入"));
        setDetail(QStringLiteral("手机 %1 已发起会话").arg(peer));
        carPlayLog(QStringLiteral("airplay phone session %1").arg(peer));
    });
    connect(&m_airPlay, &AirPlayServer::sessionActive, this, [this] {
        m_airPlayUp.store(true);
        m_airPlayWatchdog.stop();
        setStatus(QStringLiteral("会话激活"));
        setDetail(QStringLiteral("RECORD · CarPlay 会话进行中"));
        carPlayLog(QStringLiteral("airplay session active"));
        m_airPlay.setNightMode(m_nightMode);
        sendLocationNow();
    });
    connect(&m_airPlay, &AirPlayServer::videoFrameChanged, this, &CarPlaySession::videoFrameChanged);
    connect(&m_airPlay, &AirPlayServer::hostUiRequested, this, &CarPlaySession::hostUiRequested);
    connect(&m_airPlay, &AirPlayServer::nowPlayingInfo, this, &CarPlaySession::remoteNowPlaying);
    connect(&m_airPlay, &AirPlayServer::navigationInfo, this, &CarPlaySession::remoteNavigation);
    connect(&m_airPlay, &AirPlayServer::telephonyInfo, this, &CarPlaySession::remoteTelephony);
    connect(&m_airPlay, &AirPlayServer::notificationInfo, this, &CarPlaySession::remoteNotification);
    connect(&m_airPlay, &AirPlayServer::log, this, [this](const QString &msg) {
        if (msg.startsWith(QLatin1String("touch "))
            && !msg.startsWith(QLatin1String("touch dropped")))
            return;
        setDetail(msg);
        carPlayLog(QStringLiteral("airplay %1").arg(msg));
    });
    connect(&m_airPlay, &AirPlayServer::failed, this, [this](const QString &msg) {
        m_airPlayWatchdog.stop();
        setStatus(QStringLiteral("AirPlay 失败"));
        setDetail(msg);
        carPlayLog(QStringLiteral("airplay failed %1").arg(msg));
    });
    connect(&m_bonjour, &BonjourAdvertiser::log, this, [this](const QString &msg) {
        carPlayLog(QStringLiteral("bonjour %1").arg(msg));
    });
    connect(&m_bonjour, &BonjourAdvertiser::ctrlProbed, this, [this](const QString &host, quint16 port,
                                                                   const QString &status) {
        rememberPhoneIp(host);
        setDetail(QStringLiteral("已探测手机 %1:%2 %3").arg(host).arg(port).arg(status));
        carPlayLog(QStringLiteral("ctrl probed %1:%2 %3").arg(host).arg(port).arg(status));
    });
    connect(&m_bonjour, &BonjourAdvertiser::preferredHostInvalid, this, [this](const QString &host) {
        carPlayLog(QStringLiteral("preferred phone ip invalid %1").arg(host));
        if (m_lastPhoneIp == host)
            clearPhoneIp();
    });

    reloadIdentity();
    recoverStaleRunning();
    m_usbTimer.setInterval(1500);
    connect(&m_usbTimer, &QTimer::timeout, this, &CarPlaySession::refreshUsb);
    m_usbTimer.start();
    QTimer::singleShot(0, this, &CarPlaySession::refreshBluetooth);
    QTimer::singleShot(100, this, &CarPlaySession::refreshWifi);
    QTimer::singleShot(200, this, &CarPlaySession::refreshUsb);
    QTimer::singleShot(2500, this, &CarPlaySession::refreshWifi);
    QTimer::singleShot(8000, this, &CarPlaySession::refreshWifi);
    if (qEnvironmentVariableIsSet("IVI_CARPLAY_AUTOSTART")) {
        QTimer::singleShot(6000, this, [this] {
            if (!m_running && canStart())
                start();
        });
        QTimer::singleShot(14000, this, [this] {
            if (!m_running && canStart())
                start();
        });
    }
}

CarPlaySession::~CarPlaySession()
{
    if (g_carPlaySession == this)
        g_carPlaySession.clear();
    stopInternal();
    if (m_btThread) {
        m_btThread->disconnect(this);
        m_btThread->requestInterruption();
        m_btThread->wait(5000);
        delete m_btThread;
        m_btThread = nullptr;
    }
}

void CarPlaySession::applySensors(const QVariantMap &sensors)
{
    m_sensors = sensors;
    if (m_running && m_airPlayUp.load())
        sendLocationNow();
}

bool CarPlaySession::sendLocationNow()
{
    if (!m_sensors.value(QStringLiteral("hasFix")).toBool())
        return false;
    double speedMps = m_sensors.value(QStringLiteral("gpsSpeedMps")).toDouble();
    const int speedKmh = m_sensors.value(QStringLiteral("speedKmh"), -1).toInt();
    if (speedKmh >= 0)
        speedMps = speedKmh / 3.6;
    return m_airPlay.sendLocation(m_sensors.value(QStringLiteral("latitude")).toDouble(),
                                  m_sensors.value(QStringLiteral("longitude")).toDouble(),
                                  m_sensors.value(QStringLiteral("altitude")).toDouble(),
                                  speedMps,
                                  m_sensors.value(QStringLiteral("course")).toDouble(),
                                  m_sensors.value(QStringLiteral("accuracy")).toDouble());
}

QString CarPlaySession::status() const { return m_status; }
QString CarPlaySession::detail() const { return m_detail; }
QString CarPlaySession::connectionLog() const { return m_connectionLog.join(QLatin1Char('\n')); }
bool CarPlaySession::identityReady() const { return m_mfi.isReady(); }
bool CarPlaySession::running() const { return m_running; }

void CarPlaySession::appendConnectionLog(const QString &line)
{
    m_connectionLog.append(line);
    while (m_connectionLog.size() > 300)
        m_connectionLog.removeFirst();
    emit connectionLogChanged();
}

void CarPlaySession::clearConnectionLog()
{
    if (m_connectionLog.isEmpty())
        return;
    m_connectionLog.clear();
    emit connectionLogChanged();
}

bool CarPlaySession::canStart() const
{
    if (m_running || (m_btThread && m_btThread->isRunning()) || !m_mfi.isReady())
        return false;
    if (m_linkMode == 1)
        return m_usbPhoneConnected;
    return m_bluetoothConnected && m_wifiConnected;
}

int CarPlaySession::linkMode() const { return m_linkMode; }

void CarPlaySession::setLinkMode(int mode)
{
    const int normalized = mode == 1 ? 1 : 0;
    if (m_linkMode == normalized)
        return;
    m_linkMode = normalized;
    saveSettings();
    emit linkModeChanged();
    emitCanStart();
}

bool CarPlaySession::wifiConnected() const { return m_wifiConnected; }
bool CarPlaySession::bluetoothConnected() const { return m_bluetoothConnected; }
bool CarPlaySession::usbPhoneConnected() const { return m_usbPhoneConnected; }
QString CarPlaySession::usbPhoneLabel() const { return m_usbPhoneLabel; }
QString CarPlaySession::wifiSsid() const { return m_wifiSsid; }
QString CarPlaySession::wifiIpv4() const { return m_wifiIpv4; }
QString CarPlaySession::wifiPassword() const { return m_wifiPassword; }

void CarPlaySession::setWifiPassword(const QString &password)
{
    if (m_wifiPassword == password)
        return;
    // 忽略 TextField 初始化/误触写出的短串，避免把已保存密码冲掉
    if (!password.isEmpty() && password.size() < 8 && m_wifiPassword.size() >= 8)
        return;
    m_wifiPassword = password;
    if (password.size() >= 8)
        saveSettings();
    emit wifiChanged();
    emitCanStart();
}

QString CarPlaySession::bluetoothAddress() const { return m_bluetoothAddress; }
QString CarPlaySession::bluetoothName() const { return m_bluetoothName; }
QVariantList CarPlaySession::wifiNetworks() const { return m_wifiNetworks; }
QVariantList CarPlaySession::bluetoothDevices() const { return m_bluetoothDevices; }
bool CarPlaySession::bluetoothScanning() const { return m_bluetoothScanning; }
bool CarPlaySession::softApMode() const
{
#ifdef Q_OS_LINUX
    if (qEnvironmentVariableIsSet("IVI_CARPLAY_WIFI_CLIENT"))
        return false;
    if (qEnvironmentVariableIsSet("IVI_CARPLAY_AP"))
        return true;
    return QFile::exists(QStringLiteral("/usr/sbin/hostapd"))
        || QFile::exists(QStringLiteral("/usr/bin/hostapd"))
        || QFile::exists(QStringLiteral("/sbin/hostapd"));
#else
    return false;
#endif
}
QImage CarPlaySession::videoFrame() const { return m_airPlay.videoFrame(); }
bool CarPlaySession::hasVideo() const { return !m_airPlay.videoFrame().isNull(); }
int CarPlaySession::displayWidth() const { return m_airPlay.displayWidth(); }
int CarPlaySession::displayHeight() const { return m_airPlay.displayHeight(); }
int CarPlaySession::safeAreaTop() const { return m_airPlay.safeAreaTop(); }
int CarPlaySession::safeAreaBottom() const { return m_airPlay.safeAreaBottom(); }
int CarPlaySession::safeAreaLeft() const { return m_airPlay.safeAreaLeft(); }
int CarPlaySession::safeAreaRight() const { return m_airPlay.safeAreaRight(); }
bool CarPlaySession::nightMode() const { return m_nightMode; }

void CarPlaySession::setNightMode(bool night)
{
    if (m_nightMode == night)
        return;
    m_nightMode = night;
    saveSettings();
    emit nightModeChanged();
    if (m_running)
        m_airPlay.setNightMode(night);
}

void CarPlaySession::setDisplaySize(int width, int height)
{
    m_airPlay.setDisplaySize(width, height);
    emit displaySizeChanged();
}

void CarPlaySession::setSafeAreaInsets(int top, int bottom, int left, int right)
{
    m_airPlay.setSafeAreaInsets(top, bottom, left, right);
    saveSettings();
    emit safeAreaChanged();
}

void CarPlaySession::sendTouch(double xNorm, double yNorm, bool down)
{
    m_airPlay.sendTouch(xNorm, yNorm, down);
}

bool CarPlaySession::sendHardKey(const QString &key, bool down)
{
    return m_airPlay.sendHardKey(key, down);
}

void CarPlaySession::loadSettings()
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("carplay"));
    m_bluetoothAddress = normalizeMac(settings.value(QStringLiteral("bluetoothAddress")).toString());
    m_bluetoothName = settings.value(QStringLiteral("bluetoothName")).toString();
    m_wifiSsid = settings.value(QStringLiteral("wifiSsid")).toString();
    m_wifiPassword = settings.value(QStringLiteral("wifiPassword")).toString();
    m_lastPhoneIp = settings.value(QStringLiteral("lastPhoneIp")).toString().trimmed();
    m_linkMode = settings.value(QStringLiteral("linkMode"), 0).toInt() == 1 ? 1 : 0;
    m_nightMode = settings.value(QStringLiteral("nightMode"), false).toBool();
    m_airPlay.setSafeAreaInsets(settings.value(QStringLiteral("safeTop"), 0).toInt(),
                                settings.value(QStringLiteral("safeBottom"), 0).toInt(),
                                settings.value(QStringLiteral("safeLeft"), 0).toInt(),
                                settings.value(QStringLiteral("safeRight"), 0).toInt());
    settings.endGroup();
}

void CarPlaySession::saveSettings() const
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("carplay"));
    settings.setValue(QStringLiteral("bluetoothAddress"), m_bluetoothAddress);
    settings.setValue(QStringLiteral("bluetoothName"), m_bluetoothName);
    settings.setValue(QStringLiteral("wifiSsid"), m_wifiSsid);
    settings.setValue(QStringLiteral("wifiPassword"), m_wifiPassword);
    settings.setValue(QStringLiteral("lastPhoneIp"), m_lastPhoneIp);
    settings.setValue(QStringLiteral("linkMode"), m_linkMode);
    settings.setValue(QStringLiteral("nightMode"), m_nightMode);
    settings.setValue(QStringLiteral("safeTop"), m_airPlay.safeAreaTop());
    settings.setValue(QStringLiteral("safeBottom"), m_airPlay.safeAreaBottom());
    settings.setValue(QStringLiteral("safeLeft"), m_airPlay.safeAreaLeft());
    settings.setValue(QStringLiteral("safeRight"), m_airPlay.safeAreaRight());
    settings.endGroup();
}

void CarPlaySession::rememberPhoneIp(const QString &ip)
{
    QString host = ip.trimmed();
    if (host.startsWith(QLatin1Char('['))) {
        const int end = host.indexOf(QLatin1Char(']'));
        host = end > 0 ? host.mid(1, end - 1) : host;
    } else {
        const int colon = host.lastIndexOf(QLatin1Char(':'));
        if (colon > 0 && host.count(QLatin1Char(':')) == 1)
            host = host.left(colon);
    }
    const QHostAddress addr(host);
    if (addr.isNull() || addr.isLoopback() || addr == QHostAddress::AnyIPv4)
        return;
    host = addr.toString();
    const QString selfIp = ExistingWifi::primaryIpv4();
    if (!selfIp.isEmpty() && host == selfIp)
        return;
    for (const QNetworkInterface &iface : QNetworkInterface::allInterfaces()) {
        for (const QNetworkAddressEntry &e : iface.addressEntries()) {
            if (e.ip().protocol() == QAbstractSocket::IPv4Protocol && e.ip() == addr)
                return;
        }
    }
    if (m_lastPhoneIp == host)
        return;
    m_lastPhoneIp = host;
    m_bonjour.setPreferredHost(host);
    saveSettings();
    carPlayLog(QStringLiteral("remember phone ip %1").arg(host));
}

void CarPlaySession::clearPhoneIp()
{
    if (m_lastPhoneIp.isEmpty())
        return;
    carPlayLog(QStringLiteral("clear phone ip %1").arg(m_lastPhoneIp));
    m_lastPhoneIp.clear();
    m_bonjour.setPreferredHost(QString());
    saveSettings();
}

void CarPlaySession::reloadIdentity()
{
    const bool wasReady = m_mfi.isReady();
    if (m_mfi.load(LocalMfiAuth::defaultDirectory())) {
        setStatus(QStringLiteral("身份就绪"));
        setDetail(QStringLiteral("LOCAL MFi v%1").arg(m_mfi.protocolMajor()));
    } else {
        setStatus(QStringLiteral("身份缺失"));
        setDetail(m_mfi.errorString());
    }
    if (wasReady != m_mfi.isReady())
        emit identityReadyChanged();
}

void CarPlaySession::refreshWifi()
{
    if (m_wifiRefreshing.exchange(true))
        return;
    (void)QtConcurrent::run([this]() {
        const ExistingWifi wifi = ExistingWifi::query();
        const bool connected = ExistingWifi::isConnected();
        QString ssid = wifi.ssid;
        QString resolved;
        if (connected) {
            if (ssid.isEmpty())
                ssid = ExistingWifi::currentSsid();
            resolved = ExistingWifi::profilePassword(ssid);
            QSettings s;
            s.beginGroup(QStringLiteral("carplay"));
            const QString savedSsid = s.value(QStringLiteral("wifiSsid")).toString();
            const QString savedPass = s.value(QStringLiteral("wifiPassword")).toString();
            s.endGroup();
            if (!savedPass.isEmpty()
                && (savedSsid.isEmpty() || savedSsid == ssid)
                && (resolved.isEmpty() || resolved.size() < 8))
                resolved = savedPass;
            if (resolved.isEmpty()) {
                s.beginGroup(QStringLiteral("General"));
                const QString gSsid = s.value(QStringLiteral("wifiSsid")).toString();
                const QString gPass = s.value(QStringLiteral("wifiPassword")).toString();
                s.endGroup();
                if (!gPass.isEmpty() && (gSsid.isEmpty() || gSsid == ssid))
                    resolved = gPass;
            }
        }
        const QString ipv4 = wifi.ipv4;
        const int channel = wifi.channel;
        QMetaObject::invokeMethod(this, [this, connected, ssid, resolved, ipv4, channel]() {
            m_wifiConnected = connected;
            m_wifiIpv4 = connected ? ipv4 : QString();
            if (connected) {
                if (!ssid.isEmpty())
                    m_wifiSsid = ssid;
                if (!resolved.isEmpty()
                    && (m_wifiPassword.isEmpty() || m_wifiPassword.size() < 8 || m_wifiPassword != resolved)) {
                    m_wifiPassword = resolved;
                    saveSettings();
                }
                m_wifiNetworks.clear();
                setDetail(m_wifiPassword.size() < 8
                              ? QStringLiteral("已连 Wi‑Fi：%1 · %2 · 缺密码").arg(m_wifiSsid, ipv4)
                              : QStringLiteral("已连 Wi‑Fi：%1 · %2 · ch%3")
                                    .arg(m_wifiSsid, ipv4)
                                    .arg(channel));
                emit wifiNetworksChanged();
            } else {
                setDetail(QStringLiteral("未连 Wi‑Fi"));
            }
            emit wifiChanged();
            emitCanStart();
            m_wifiRefreshing = false;
        }, Qt::QueuedConnection);
    });
}

void CarPlaySession::scanWifiNetworks()
{
    if (m_wifiRefreshing.exchange(true))
        return;
    (void)QtConcurrent::run([this]() {
        const QVariantList networks = ExistingWifi::scanNetworks();
        QMetaObject::invokeMethod(this, [this, networks]() {
            m_wifiNetworks = networks;
            if (m_wifiSsid.isEmpty() && !m_wifiNetworks.isEmpty())
                m_wifiSsid = m_wifiNetworks.first().toMap().value(QStringLiteral("ssid")).toString();
            emit wifiNetworksChanged();
            emit wifiChanged();
            emitCanStart();
            m_wifiRefreshing = false;
        }, Qt::QueuedConnection);
    });
}

void CarPlaySession::refreshBluetooth()
{
    if (m_btRefreshing.exchange(true))
        return;
    (void)QtConcurrent::run([this]() {
        const QVariantList devices = BluetoothDevices::listDevices();
        QMetaObject::invokeMethod(this, [this, devices]() {
            m_bluetoothDevices = devices;

            QString connectedAddr;
            QString connectedName;
            QString pairedAddr;
            QString pairedName;
            bool selectedStillPaired = false;

            for (const QVariant &item : m_bluetoothDevices) {
                const QVariantMap map = item.toMap();
                const QString addr = normalizeMac(map.value(QStringLiteral("address")).toString());
                if (addr.size() != 17)
                    continue;
                const bool paired = map.value(QStringLiteral("paired")).toBool();
                const bool connected = map.value(QStringLiteral("connected")).toBool();
                const QString name = map.value(QStringLiteral("name")).toString();
                if (addr == m_bluetoothAddress && paired)
                    selectedStillPaired = true;
                if (paired && connected && connectedAddr.isEmpty()) {
                    connectedAddr = addr;
                    connectedName = name;
                } else if (paired && pairedAddr.isEmpty()) {
                    pairedAddr = addr;
                    pairedName = name;
                }
            }

            bool ghostConnected = false;
            if (connectedAddr.isEmpty()) {
                for (const QVariant &item : m_bluetoothDevices) {
                    const QVariantMap map = item.toMap();
                    const QString addr = normalizeMac(map.value(QStringLiteral("address")).toString());
                    if (addr.size() != 17)
                        continue;
                    if (map.value(QStringLiteral("connected")).toBool()
                        && !map.value(QStringLiteral("paired")).toBool()) {
                        ghostConnected = true;
                        if (m_bluetoothAddress.size() != 17) {
                            m_bluetoothAddress = addr;
                            m_bluetoothName = map.value(QStringLiteral("name")).toString();
                        }
                        break;
                    }
                }
            }

            if (!connectedAddr.isEmpty()) {
                m_bluetoothAddress = connectedAddr;
                m_bluetoothName = connectedName;
                saveSettings();
                setStatus(QStringLiteral("手机已连接"));
                setDetail(connectedName.isEmpty()
                              ? connectedAddr
                              : QStringLiteral("%1 · %2").arg(connectedName, connectedAddr));
            } else if (ghostConnected) {
                setStatus(QStringLiteral("蓝牙配对失效"));
                setDetail(QStringLiteral("请在手机忘记 100ask 后重新配对"));
            } else if (!selectedStillPaired) {
                if (!pairedAddr.isEmpty()) {
                    m_bluetoothAddress = pairedAddr;
                    m_bluetoothName = pairedName;
                    saveSettings();
                } else if (!m_bluetoothAddress.isEmpty()) {
                    m_bluetoothAddress.clear();
                    m_bluetoothName.clear();
                    saveSettings();
                }
            }

            m_bluetoothPaired = false;
            m_bluetoothConnected = false;
            if (m_bluetoothAddress.size() == 17) {
                for (const QVariant &item : m_bluetoothDevices) {
                    const QVariantMap map = item.toMap();
                    if (normalizeMac(map.value(QStringLiteral("address")).toString()) != m_bluetoothAddress)
                        continue;
                    if (map.value(QStringLiteral("paired")).toBool())
                        m_bluetoothPaired = true;
                    if (map.value(QStringLiteral("connected")).toBool())
                        m_bluetoothConnected = true;
                }
                if (!m_bluetoothPaired)
                    m_bluetoothPaired = selectedStillPaired || !connectedAddr.isEmpty();
                if (!m_bluetoothConnected && connectedAddr == m_bluetoothAddress)
                    m_bluetoothConnected = true;
            }

            emit bluetoothChanged();
            emit bluetoothDevicesChanged();
            emitCanStart();
            m_btRefreshing = false;
        }, Qt::QueuedConnection);
    });
}

void CarPlaySession::scanBluetooth(int timeoutMs)
{
    if (m_bluetoothScanning)
        return;
    m_bluetoothScanning = true;
    emit bluetoothScanningChanged();
    setStatus(QStringLiteral("扫描蓝牙"));
    setDetail(QStringLiteral("正在查找附近手机…"));
    const int ms = qBound(5000, timeoutMs, 30000);
    (void)QtConcurrent::run([this, ms]() {
        const QVariantList listed = BluetoothDevices::scanDevices(ms);
        QMetaObject::invokeMethod(this, [this, listed]() {
            m_bluetoothDevices = listed;
            m_bluetoothScanning = false;
            emit bluetoothScanningChanged();
            emit bluetoothDevicesChanged();
            emit bluetoothChanged();
            emitCanStart();
            setStatus(QStringLiteral("扫描完成"));
            setDetail(QStringLiteral("发现 %1 台设备，点选并配对").arg(m_bluetoothDevices.size()));
        }, Qt::QueuedConnection);
    });
}

void CarPlaySession::selectWifi(const QString &ssid)
{
    if (m_wifiSsid == ssid)
        return;
    m_wifiSsid = ssid;
    m_wifiPassword.clear();
    emit wifiChanged();
}

bool CarPlaySession::connectWifi(const QString &ssid, const QString &password)
{
    QString error;
    if (!ExistingWifi::connectTo(ssid, password, &error)) {
        setStatus(QStringLiteral("Wi‑Fi 失败"));
        setDetail(error);
        return false;
    }
    m_wifiSsid = ssid;
    m_wifiPassword = password;
    for (int i = 0; i < 20; ++i) {
        QThread::msleep(250);
        if (ExistingWifi::isConnected() && ExistingWifi::currentSsid() == ssid)
            break;
    }
    refreshWifi();
    if (!m_wifiConnected) {
        setStatus(QStringLiteral("Wi‑Fi 失败"));
        setDetail(QStringLiteral("已发起连接，但尚未拿到 IP"));
        return false;
    }
    setStatus(QStringLiteral("Wi‑Fi 已连接"));
    setDetail(m_wifiSsid);
    return true;
}

void CarPlaySession::selectBluetooth(const QString &address, const QString &name)
{
    const QString normalized = normalizeMac(address);
    m_bluetoothAddress = normalized;
    m_bluetoothName = name;
    saveSettings();
    emit bluetoothChanged();
    emitCanStart();
    setStatus(QStringLiteral("已选择手机"));
    setDetail(name.isEmpty() ? normalized : QStringLiteral("%1 · %2").arg(name, normalized));
}

bool CarPlaySession::pairBluetooth(const QString &address)
{
    const QString normalized = normalizeMac(address);
    setStatus(QStringLiteral("等待确认配对码"));
#ifdef Q_OS_WIN
    setDetail(QStringLiteral("请在电脑弹窗和手机上都点「配对」"));
#else
    setDetail(QStringLiteral("请在手机上确认配对"));
#endif

    QString error;
    if (!BluetoothDevices::authenticate(normalized, &error)) {
        setStatus(QStringLiteral("蓝牙配对失败"));
        setDetail(error);
        refreshBluetooth();
        return false;
    }
    if (!BluetoothDevices::isPaired(normalized)) {
        setStatus(QStringLiteral("蓝牙配对失败"));
        setDetail(QStringLiteral("手机未确认配对码"));
        refreshBluetooth();
        return false;
    }

    QString name;
    for (const QVariant &item : BluetoothDevices::listDevices()) {
        const QVariantMap map = item.toMap();
        if (normalizeMac(map.value(QStringLiteral("address")).toString()) == normalized) {
            name = map.value(QStringLiteral("name")).toString();
            break;
        }
    }
    selectBluetooth(normalized, name);
    refreshBluetooth();
    setStatus(QStringLiteral("蓝牙已配对"));
    setDetail(name.isEmpty() ? normalized : name);
    return true;
}

void CarPlaySession::recoverStaleRunning()
{
    if (!m_running)
        return;
    if (m_btThread && m_btThread->isRunning())
        return;
    if (m_airPlay.isListening() || m_airPlayUp.load())
        return;
    if (m_btThread) {
        m_btThread->deleteLater();
        m_btThread = nullptr;
    }
    setRunning(false);
}

void CarPlaySession::emitCanStart()
{
    emit canStartChanged();
}

void CarPlaySession::reconnectLast()
{
    start();
}

void CarPlaySession::refreshUsb()
{
    QString label;
    const bool present = UsbIapTransport::applePhonePresent(&label);
    if (present == m_usbPhoneConnected && label == m_usbPhoneLabel)
        return;
    m_usbPhoneConnected = present;
    m_usbPhoneLabel = present ? label : QString();
    emit usbChanged();
    emitCanStart();
}

QString CarPlaySession::wiredAdvertiseIpv4() const
{
    const QStringList prefer{QStringLiteral("usb0"), QStringLiteral("usb1"),
                             QStringLiteral("rndis0"), QStringLiteral("eth1")};
    for (const QString &name : prefer) {
        const QNetworkInterface iface = QNetworkInterface::interfaceFromName(name);
        if (!iface.isValid())
            continue;
        for (const QNetworkAddressEntry &e : iface.addressEntries()) {
            if (e.ip().protocol() != QAbstractSocket::IPv4Protocol)
                continue;
            if (e.ip().isNull() || e.ip().isLoopback() || e.ip().isLinkLocal())
                continue;
            return e.ip().toString();
        }
    }
    return ExistingWifi::primaryIpv4();
}

void CarPlaySession::start()
{
    recoverStaleRunning();
    if (m_running || m_airPlay.isListening() || (m_btThread && m_btThread->isRunning())) {
        setDetail(QStringLiteral("正在连接中，请先点「断开」"));
        setRunning(true);
        emitCanStart();
        return;
    }
    if (m_btThread) {
        m_btThread->disconnect(this);
        m_btThread->deleteLater();
        m_btThread = nullptr;
    }
    if (!m_mfi.isReady()) {
        reloadIdentity();
        if (!m_mfi.isReady()) {
            setStatus(QStringLiteral("无法启动"));
            setDetail(m_mfi.errorString());
            emitCanStart();
            return;
        }
    }

    setRunning(true);
    setStatus(QStringLiteral("启动中"));
    emitCanStart();

    QTimer::singleShot(0, this, [this]() {
        if (!m_running)
            return;
        if (m_linkMode == 1) {
            refreshUsb();
            if (!m_usbPhoneConnected) {
                setRunning(false);
                setStatus(QStringLiteral("需要 USB 手机"));
                setDetail(QStringLiteral("请将 iPhone 插入前排 USB 互联口"));
                emitCanStart();
                return;
            }
            beginWired();
            return;
        }
        refreshWifi();
        refreshBluetooth();
#ifdef Q_OS_LINUX
        const bool canUseAp = !qEnvironmentVariableIsSet("IVI_CARPLAY_WIFI_CLIENT");
#else
        const bool canUseAp = false;
#endif
        if (!m_running)
            return;
        if (!m_wifiConnected && !canUseAp) {
            setRunning(false);
            setStatus(QStringLiteral("需要 Wi‑Fi"));
            setDetail(QStringLiteral("请先选择并连接 Wi‑Fi"));
            emitCanStart();
            return;
        }
        if (!m_bluetoothConnected) {
            setRunning(false);
            setStatus(QStringLiteral("需要蓝牙已连接"));
            setDetail(QStringLiteral("请先配对并连接 iPhone 蓝牙"));
            emitCanStart();
            return;
        }
        if (m_bluetoothAddress.size() != 17) {
            setRunning(false);
            setStatus(QStringLiteral("需要选择手机"));
            setDetail(QStringLiteral("请先配对并选择 iPhone"));
            emitCanStart();
            return;
        }
        if (!m_bluetoothPaired && !BluetoothDevices::isPaired(m_bluetoothAddress)) {
            setRunning(false);
            setStatus(QStringLiteral("手机未配对"));
            setDetail(QStringLiteral("请先完成配对码确认，再开始 CarPlay"));
            emitCanStart();
            return;
        }
        m_bluetoothPaired = true;
        if (!m_running)
            return;
        beginWireless();
    });
}

void CarPlaySession::stop()
{
    stopInternal();
    setStatus(m_mfi.isReady() ? QStringLiteral("身份就绪") : QStringLiteral("已停止"));
    setDetail(m_mfi.isReady()
                  ? QStringLiteral("LOCAL MFi v%1").arg(m_mfi.protocolMajor())
                  : m_mfi.errorString());
}

void CarPlaySession::stopInternal()
{
    m_airPlayWatchdog.stop();
    m_airPlayNudge.stop();
    m_airPlayUp.store(true);
    setRunning(false);
    if (m_btThread)
        m_btThread->requestInterruption();
    m_bonjour.stop();
    m_airPlay.stop();
    WifiAccessPoint::instance().stop();
    m_airPlayUp.store(false);
    emit remotesCleared();
    emitCanStart();
}

void CarPlaySession::beginWired()
{
    refreshUsb();
    if (!m_usbPhoneConnected) {
        setStatus(QStringLiteral("需要 USB 手机"));
        setDetail(QStringLiteral("请将 iPhone 插入前排 USB 互联口"));
        setRunning(false);
        return;
    }

    const QString ipv4 = wiredAdvertiseIpv4();
    m_airPlayUp.store(false);
    m_deviceId = derivedAirPlayDeviceId(m_airPlayIdentity);
    setDisplaySize(1024, 600);
    carPlayLog(QStringLiteral("display size 1024x600"));

    const QString sourceVersion = QStringLiteral("950.7.1");
    if (!m_airPlay.isListening()) {
        if (!m_airPlay.start(&m_airPlayIdentity,
                             &m_mfi,
                             QStringLiteral("MP157-IVI"),
                             m_deviceId,
                             QStringLiteral("MP157-IVI"),
                             QHostAddress::AnyIPv4,
                             sourceVersion,
                             localBluetoothMacFallback())) {
            setStatus(QStringLiteral("AirPlay 启动失败"));
            setRunning(false);
            return;
        }
    }

    QMap<QString, QString> txt;
    txt.insert(QStringLiteral("deviceid"), m_deviceId);
    txt.insert(QStringLiteral("features"), QStringLiteral("0x5653aee2,0x61"));
    txt.insert(QStringLiteral("flags"), QStringLiteral("0x4"));
    txt.insert(QStringLiteral("model"), QStringLiteral("MP157-IVI"));
    txt.insert(QStringLiteral("srcvers"), sourceVersion);
    txt.insert(QStringLiteral("protovers"), QStringLiteral("1.1"));
    txt.insert(QStringLiteral("pi"), m_airPlayIdentity.pairingId());
    txt.insert(QStringLiteral("pk"), m_airPlayIdentity.publicKeyHex());
    if (!ipv4.isEmpty()) {
        if (!m_bonjour.start(QStringLiteral("MP157-IVI"), m_airPlay.port(), txt, QHostAddress(ipv4),
                             m_deviceId, sourceVersion)) {
            carPlayLog(QStringLiteral("bonjour wired start failed ip=%1").arg(ipv4));
        } else {
            m_bonjour.setPreferredHost(m_lastPhoneIp);
            m_bonjour.browseNow();
        }
    }

    setStatus(QStringLiteral("连接 USB"));
    setDetail(m_usbPhoneLabel.isEmpty() ? QStringLiteral("iAP2 协商中") : m_usbPhoneLabel);
    carPlayLog(QStringLiteral("begin wired label=%1 ip=%2 port=%3")
                   .arg(m_usbPhoneLabel, ipv4.isEmpty() ? QStringLiteral("-") : ipv4)
                   .arg(m_airPlay.port()));

    const QString deviceId = m_deviceId;
    const QString publicKey = m_airPlayIdentity.publicKeyHex();
    const quint16 airPlayPort = m_airPlay.port();
    const QString hostIp = ipv4;
    const QString usbLabel = m_usbPhoneLabel;
    LocalMfiAuth *mfi = &m_mfi;

    m_btThread = QThread::create([this, deviceId, publicKey, airPlayPort, hostIp, usbLabel, mfi] {
        auto report = [this](const QString &status, const QString &detail) {
            carPlayLog(status + QLatin1Char(' ') + detail);
            QMetaObject::invokeMethod(this, [this, status, detail] {
                setStatus(status);
                setDetail(detail);
            }, Qt::QueuedConnection);
        };

        UsbIapTransport usb;
        QString usbErr;
        report(QStringLiteral("USB 打开"), usbLabel.isEmpty() ? QStringLiteral("Apple") : usbLabel);
        if (!usb.open(&usbErr)) {
            report(QStringLiteral("USB 失败"), usbErr);
            QMetaObject::invokeMethod(this, [this] { stopInternal(); }, Qt::QueuedConnection);
            return;
        }

        Iap2LinkSession link;
        link.setCallbacks(
            [&usb](const QByteArray &data) { return usb.writeBytes(data); },
            [&usb](int maxBytes) { return usb.readBytes(maxBytes, 50); });
        link.start(true, iap2WirelessLinkConfig());

        Iap2Protocol::WirelessIdentity identity;
        identity.bluetoothMac = localBluetoothMacFallback();
        identity.ssid = QStringLiteral("USB");

        Iap2WirelessBootstrap::Endpoint endpoint;
        endpoint.ssid = QStringLiteral("USB");
        endpoint.passphrase = QStringLiteral("usbcarplay");
        endpoint.channel = 1;
        endpoint.securityType = 2;
        if (!hostIp.isEmpty())
            endpoint.ipAddresses = QStringList{hostIp};
        endpoint.airPlayPort = airPlayPort;
        endpoint.deviceIdentifier = deviceId;
        endpoint.publicKey = publicKey;
        endpoint.sourceVersion = QStringLiteral("950.7.1");

        bool startReported = false;
        Iap2WirelessBootstrap bootstrap;
        const auto result = bootstrap.run(
            link, *mfi, identity, endpoint, 90000,
            [&](const QString &msg) {
                report(QStringLiteral("iAP2"), msg);
                if (!startReported && msg.contains(QStringLiteral("tx=0x4301"))) {
                    startReported = true;
                    report(QStringLiteral("等待 AirPlay"),
                           QStringLiteral("已发 StartSession · USB · 等 %1:%2")
                               .arg(hostIp.isEmpty() ? QStringLiteral("0.0.0.0") : hostIp)
                               .arg(airPlayPort));
                    QMetaObject::invokeMethod(this, [this] {
                        m_airPlayWatchdog.start();
                        m_airPlayNudge.start();
                        m_bonjour.browseNow();
                    }, Qt::QueuedConnection);
                }
            },
            [this] {
                return m_running && !QThread::currentThread()->isInterruptionRequested();
            });

        carPlayLog(QStringLiteral("iap2 wired bootstrap done status=%1 airplayUp=%2")
                       .arg(int(result.status))
                       .arg(m_airPlayUp.load()));
        link.stop();
        usb.close();

        if (QThread::currentThread()->isInterruptionRequested() || !m_running)
            return;
        if (result.status != Iap2WirelessBootstrap::Status::Ok && !m_airPlayUp.load()) {
            report(QStringLiteral("USB 握手失败"), result.error);
            QMetaObject::invokeMethod(this, [this] { stopInternal(); }, Qt::QueuedConnection);
        }
    });

    connect(m_btThread, &QThread::finished, this, [this] {
        if (m_btThread) {
            m_btThread->deleteLater();
            m_btThread = nullptr;
        }
        emitCanStart();
    });
    m_btThread->start();
}

void CarPlaySession::beginWireless()
{
    ExistingWifi wifi = ExistingWifi::query();
#ifdef Q_OS_LINUX
    const bool forceClient = qEnvironmentVariableIsSet("IVI_CARPLAY_WIFI_CLIENT");
    const bool preferAp = !forceClient
        && (qEnvironmentVariableIsSet("IVI_CARPLAY_AP") || !ExistingWifi::isConnected());
    if (preferAp) {
        QString ssid = m_wifiSsid.isEmpty() ? QStringLiteral("MP157-CarPlay") : m_wifiSsid;
        QString pass = m_wifiPassword;
        if (pass.size() < 8)
            pass = QStringLiteral("mp157ivi");
        QString apError;
        setStatus(QStringLiteral("启动热点"));
        setDetail(QStringLiteral("%1 · ch6").arg(ssid));
        if (WifiAccessPoint::instance().start(ssid, pass, 6, &apError)) {
            const auto ap = WifiAccessPoint::instance().info();
            wifi.ssid = ap.ssid;
            wifi.ipv4 = ap.ipv4;
            wifi.mac = ap.mac;
            wifi.channel = ap.channel;
            wifi.bssid = ap.bssid;
            m_wifiSsid = ap.ssid;
            m_wifiPassword = ap.password;
            m_wifiConnected = true;
            saveSettings();
            emit wifiChanged();
            carPlayLog(QStringLiteral("access point up ssid=%1 ip=%2 ch=%3")
                           .arg(ap.ssid, ap.ipv4)
                           .arg(ap.channel));
        } else {
            carPlayLog(QStringLiteral("access point failed: %1").arg(apError));
            if (!ExistingWifi::isConnected()) {
                setStatus(QStringLiteral("热点失败"));
                setDetail(apError);
                setRunning(false);
                return;
            }
        }
    }
#endif

    const QString ipv4 = wifi.ipv4.isEmpty() ? ExistingWifi::primaryIpv4() : wifi.ipv4;
    if (ipv4.isEmpty()) {
        setStatus(QStringLiteral("无 IPv4"));
        setDetail(QStringLiteral("未接入可用局域网"));
        setRunning(false);
        return;
    }

    m_wifiSsid = wifi.ssid.isEmpty() ? m_wifiSsid : wifi.ssid;
    emit wifiChanged();

    if (m_wifiPassword.isEmpty()) {
        setStatus(QStringLiteral("需要 Wi‑Fi 密码"));
        setDetail(QStringLiteral("已连网也要填写同一 Wi‑Fi 密码，才能发给手机"));
        setRunning(false);
        return;
    }
    ExistingWifi wifiInfo = wifi;
    if (wifiInfo.channel <= 0) {
        wifiInfo = ExistingWifi::query();
    }
    if (wifiInfo.channel <= 0 && WifiAccessPoint::instance().isRunning()) {
        wifiInfo.channel = WifiAccessPoint::instance().info().channel;
        wifiInfo.bssid = WifiAccessPoint::instance().info().bssid;
    }
    if (wifiInfo.channel <= 0) {
        setStatus(QStringLiteral("无法读取 Wi‑Fi 信道"));
        setDetail(QStringLiteral("请确认已连 WLAN 后重试（需要 Channel）"));
        carPlayLog(QStringLiteral("abort: wifi channel unresolved ssid=%1").arg(wifiInfo.ssid));
        setRunning(false);
        return;
    }

    m_airPlayUp.store(false);
    m_deviceId = derivedAirPlayDeviceId(m_airPlayIdentity);

    {
        // MP157 7" RGB: 1024x600
        const int targetW = 1024;
        const int targetH = 600;
        setDisplaySize(targetW, targetH);
        carPlayLog(QStringLiteral("display size %1x%2").arg(targetW).arg(targetH));
    }

    const QString sourceVersion = QStringLiteral("950.7.1");
    if (!m_airPlay.isListening()) {
        if (!m_airPlay.start(&m_airPlayIdentity,
                             &m_mfi,
                             QStringLiteral("MP157-IVI"),
                             m_deviceId,
                             QStringLiteral("MP157-IVI"),
                             QHostAddress::AnyIPv4,
                             sourceVersion,
                             localBluetoothMacFallback())) {
            setStatus(QStringLiteral("AirPlay 启动失败"));
            setRunning(false);
            return;
        }
    } else {
        carPlayLog(QStringLiteral("airplay reuse port %1").arg(m_airPlay.port()));
    }

    QMap<QString, QString> txt;
    txt.insert(QStringLiteral("deviceid"), m_deviceId);
    txt.insert(QStringLiteral("features"), QStringLiteral("0x5653aee2,0x61"));
    txt.insert(QStringLiteral("flags"), QStringLiteral("0x4"));
    txt.insert(QStringLiteral("model"), QStringLiteral("MP157-IVI"));
    txt.insert(QStringLiteral("srcvers"), sourceVersion);
    txt.insert(QStringLiteral("protovers"), QStringLiteral("1.1"));
    txt.insert(QStringLiteral("pi"), m_airPlayIdentity.pairingId());
    txt.insert(QStringLiteral("pk"), m_airPlayIdentity.publicKeyHex());

    if (!m_bonjour.start(QStringLiteral("MP157-IVI"), m_airPlay.port(), txt, QHostAddress(ipv4),
                         m_deviceId, sourceVersion)) {
        setStatus(QStringLiteral("Bonjour 失败"));
        m_airPlay.stop();
        setRunning(false);
        return;
    }
    m_bonjour.setPreferredHost(m_lastPhoneIp);
    m_bonjour.browseNow();

    setStatus(QStringLiteral("连接蓝牙"));
    setDetail(m_bluetoothName.isEmpty() ? m_bluetoothAddress
                                        : QStringLiteral("%1 · %2").arg(m_bluetoothName, m_bluetoothAddress));

    const QString ssid = m_wifiSsid;
    const QString pass = m_wifiPassword;
    const QString btAddr = m_bluetoothAddress;
    const QString deviceId = m_deviceId;
    const QString publicKey = m_airPlayIdentity.publicKeyHex();
    const quint16 airPlayPort = m_airPlay.port();
    const QString hostIp = ipv4;
    const quint8 channel = quint8(qBound(0, wifiInfo.channel, 255));
    const QByteArray bssid = wifiInfo.bssid.size() == 6 ? wifiInfo.bssid : wifi.bssid;
    LocalMfiAuth *mfi = &m_mfi;

    carPlayLog(QStringLiteral("begin wireless ssid=%1 bt=%2 ip=%3 port=%4 passLen=%5 ch=%6 bssid=%7 deviceId=%8")
                   .arg(ssid, btAddr, hostIp)
                   .arg(airPlayPort)
                   .arg(pass.size())
                   .arg(channel)
                   .arg(QString::fromLatin1(bssid.toHex(':')), deviceId));

    m_btThread = QThread::create([this, ssid, pass, btAddr, deviceId, publicKey, airPlayPort, hostIp, channel, bssid, mfi] {
        auto report = [this](const QString &status, const QString &detail) {
            carPlayLog(status + QLatin1Char(' ') + detail);
            QMetaObject::invokeMethod(this, [this, status, detail] {
                setStatus(status);
                setDetail(detail);
            }, Qt::QueuedConnection);
        };

        // 只摘掉会抢 RFCOMM 的 profile，不要整链 disconnect（否则 ACL 闪断、手机显示未连接）
        auto btCtl = [](const QStringList &args, int waitMs = 12000) {
            QProcess p;
            p.setProcessChannelMode(QProcess::MergedChannels);
            p.start(QStringLiteral("bluetoothctl"), args);
            if (!p.waitForFinished(waitMs))
                p.kill();
        };
        btCtl({QStringLiteral("disconnect-profile"), btAddr,
               QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb")});
        btCtl({QStringLiteral("disconnect-profile"), btAddr,
               QStringLiteral("0000111e-0000-1000-8000-00805f9b34fb")});
        btCtl({QStringLiteral("disconnect-profile"), btAddr,
               QStringLiteral("0000111f-0000-1000-8000-00805f9b34fb")});
        btCtl({QStringLiteral("disconnect-profile"), btAddr,
               QStringLiteral("0000110a-0000-1000-8000-00805f9b34fb")});
        btCtl({QStringLiteral("disconnect-profile"), btAddr,
               QStringLiteral("00001132-0000-1000-8000-00805f9b34fb")});
        btCtl({QStringLiteral("connect"), btAddr}, 20000);
        QThread::msleep(600);

        BluetoothRfcomm rfcomm;
        QString rfcommUuid = QString::fromLatin1(BluetoothRfcomm::kIap2Uuid);
        bool rfOk = false;
        QString lastErr;
        for (int attempt = 1; attempt <= 6 && !rfOk; ++attempt) {
            if (QThread::currentThread()->isInterruptionRequested() || !m_running)
                return;
            report(QStringLiteral("蓝牙握手"),
                   QStringLiteral("RFCOMM 尝试 %1/6").arg(attempt));
            rfcommUuid = QString::fromLatin1(BluetoothRfcomm::kIap2Uuid);
            rfOk = rfcomm.connectToUuid(btAddr, rfcommUuid);
            if (!rfOk) {
                lastErr = rfcomm.errorString();
                rfcommUuid = QString::fromLatin1(BluetoothRfcomm::kIapLegacyUuid);
                rfOk = rfcomm.connectToUuid(btAddr, rfcommUuid);
                if (!rfOk)
                    lastErr = rfcomm.errorString();
            }
            if (!rfOk) {
                // 保持 ACL，仅重试 RFCOMM；整链 disconnect 会导致手机侧“蓝牙总断”
                btCtl({QStringLiteral("connect"), btAddr}, 12000);
                QThread::msleep(700 * attempt);
            }
        }
        if (!rfOk) {
            report(QStringLiteral("蓝牙失败"), lastErr);
            QMetaObject::invokeMethod(this, [this] { stopInternal(); }, Qt::QueuedConnection);
            return;
        }
        report(QStringLiteral("蓝牙已连接"),
               QStringLiteral("iAP2 协商中 · uuid=%1").arg(rfcommUuid.left(8)));
        QThread::msleep(200);

        Iap2LinkSession link;
        link.setDevice(&rfcomm, false);
        // Accessory initiates detection+SYNC on wireless RFCOMM.
        link.start(true, iap2WirelessLinkConfig());

        Iap2Protocol::WirelessIdentity identity;
        identity.bluetoothMac = localBluetoothMacFallback();
        identity.ssid = ssid;

        // 手机热点 BSSID 会变，发送前重新取信道/BSSID/IPv4。
        ExistingWifi live = ExistingWifi::query();
        QString liveIp = live.ipv4.isEmpty() ? hostIp : live.ipv4;
        quint8 liveCh = channel;
        QByteArray liveBssid = bssid;
        if (live.channel > 0)
            liveCh = quint8(qBound(0, live.channel, 255));
        if (live.bssid.size() == 6)
            liveBssid = live.bssid;
        carPlayLog(QStringLiteral("wifi live ssid=%1 ip=%2 ch=%3 bssid=%4")
                       .arg(live.ssid.isEmpty() ? ssid : live.ssid, liveIp)
                       .arg(liveCh)
                       .arg(QString::fromLatin1(liveBssid.toHex(':'))));

        Iap2WirelessBootstrap::Endpoint endpoint;
        endpoint.ssid = ssid;
        endpoint.passphrase = pass;
        endpoint.channel = liveCh;
        endpoint.securityType = 2;
        endpoint.bssid = liveBssid;
        endpoint.ipAddresses = QStringList{liveIp};
        endpoint.airPlayPort = airPlayPort;
        endpoint.deviceIdentifier = deviceId;
        endpoint.publicKey = publicKey;
        endpoint.sourceVersion = QStringLiteral("950.7.1");

        bool startReported = false;
        Iap2WirelessBootstrap bootstrap;
        const auto result = bootstrap.run(
            link, *mfi, identity, endpoint, 90000,
            [&](const QString &msg) {
                report(QStringLiteral("iAP2"), msg);
                if (!startReported && msg.contains(QStringLiteral("tx=0x4301"))) {
                    startReported = true;
                    report(QStringLiteral("等待 AirPlay"),
                           QStringLiteral("已发 StartSession · 保持蓝牙 · 等 %1:%2")
                               .arg(liveIp)
                               .arg(airPlayPort));
                    QMetaObject::invokeMethod(this, [this] {
                        m_airPlayWatchdog.start();
                        m_airPlayNudge.start();
                        m_bonjour.browseNow();
                    }, Qt::QueuedConnection);
                }
            },
            [this] {
                return m_running && !m_airPlayUp.load()
                    && !QThread::currentThread()->isInterruptionRequested();
            });

        carPlayLog(QStringLiteral("iap2 bootstrap done status=%1 airplayUp=%2")
                       .arg(int(result.status))
                       .arg(m_airPlayUp.load()));
        link.stop();
        rfcomm.disconnectFromHost();

        if (QThread::currentThread()->isInterruptionRequested() || !m_running)
            return;
        if (m_airPlayUp.load())
            return;
        if (result.status == Iap2WirelessBootstrap::Status::Ok
            || result.status == Iap2WirelessBootstrap::Status::TimedOut) {
            // StartSession 已发出：保持 :7000 监听，不要拆掉会话去重握手
            report(QStringLiteral("等待手机 CarPlay"),
                   QStringLiteral("已发 StartSession，仍等 %1:7000；手机须在同一 Wi‑Fi")
                       .arg(liveIp));
            return;
        }
        report(QStringLiteral("蓝牙握手失败"), result.error);
        QMetaObject::invokeMethod(this, [this] { stopInternal(); }, Qt::QueuedConnection);
    });

    connect(m_btThread, &QThread::finished, this, [this] {
        if (m_btThread) {
            m_btThread->deleteLater();
            m_btThread = nullptr;
        }
        emitCanStart();
    });
    m_btThread->start();
}

void CarPlaySession::setStatus(const QString &status)
{
    if (m_status == status)
        return;
    m_status = status;
    emit statusChanged();
}

void CarPlaySession::setDetail(const QString &detail)
{
    if (m_detail == detail)
        return;
    m_detail = detail;
    emit detailChanged();
}

void CarPlaySession::setRunning(bool running)
{
    if (m_running == running)
        return;
    m_running = running;
    emit runningChanged();
    emitCanStart();
}
