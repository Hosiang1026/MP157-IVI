#include "SystemState.hpp"
#include "UpdateService.hpp"

#include <algorithm>

#include <QDateTime>
#include <QDir>
#include <QEventLoop>
#include <QFile>
#include <QMetaObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QSettings>
#include <QThread>
#include <QTime>
#include <QUrl>
#include <QtConcurrent>
#include <QtMath>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <wlanapi.h>
#endif

#if defined(Q_OS_LINUX)
#include "LinuxBacklight.hpp"
#include "LinuxAlsaVolume.hpp"

namespace {

QString linuxWifiIface()
{
    const QString env = qEnvironmentVariable("IVI_WIFI_IFACE").trimmed();
    return env.isEmpty() ? QStringLiteral("wlan0") : env;
}

void runQuiet(const QString &program, const QStringList &args)
{
    QProcess p;
    p.start(program, args);
    p.waitForFinished(1500);
}

struct LinuxLinkSnapshot {
    int battery = -1;
    bool powerPlugged = true;
    QString wifiName;
    int wifiSignal = 0;
    bool wifiRadio = false;
    bool bluetoothLive = false;
    bool bluetoothConnected = false;
};

void queryPowerSupply(LinuxLinkSnapshot *out)
{
    const QDir dir(QStringLiteral("/sys/class/power_supply"));
    if (!dir.exists()) {
        out->powerPlugged = true;
        out->battery = -1;
        return;
    }
    const QFileInfoList entries = dir.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
    if (entries.isEmpty()) {
        out->powerPlugged = true;
        out->battery = -1;
        return;
    }
    bool sawBattery = false;
    bool plugged = false;
    int capacity = -1;
    for (const QFileInfo &fi : entries) {
        QFile typeFile(fi.absoluteFilePath() + QStringLiteral("/type"));
        QString type = QStringLiteral("Battery");
        if (typeFile.open(QIODevice::ReadOnly))
            type = QString::fromUtf8(typeFile.readAll()).trimmed();
        if (type.contains(QStringLiteral("Mains"), Qt::CaseInsensitive)
            || type.contains(QStringLiteral("USB"), Qt::CaseInsensitive)
            || type.contains(QStringLiteral("ADP"), Qt::CaseInsensitive)) {
            QFile online(fi.absoluteFilePath() + QStringLiteral("/online"));
            if (online.open(QIODevice::ReadOnly)
                && online.readAll().trimmed().startsWith('1'))
                plugged = true;
            continue;
        }
        if (!type.contains(QStringLiteral("Battery"), Qt::CaseInsensitive))
            continue;
        sawBattery = true;
        QFile cap(fi.absoluteFilePath() + QStringLiteral("/capacity"));
        if (cap.open(QIODevice::ReadOnly)) {
            bool ok = false;
            const int v = QString::fromUtf8(cap.readAll().trimmed()).toInt(&ok);
            if (ok)
                capacity = qBound(0, v, 100);
        }
        QFile st(fi.absoluteFilePath() + QStringLiteral("/status"));
        if (st.open(QIODevice::ReadOnly)) {
            const QByteArray s = st.readAll();
            if (s.contains("Charging") || s.contains("Full"))
                plugged = true;
        }
    }
    out->powerPlugged = plugged || !sawBattery;
    out->battery = capacity;
}

bool wifiIfaceUp(const QString &iface)
{
    QFile f(QStringLiteral("/sys/class/net/%1/flags").arg(iface));
    if (!f.open(QIODevice::ReadOnly))
        return false;
    bool ok = false;
    const uint flags = QString::fromUtf8(f.readAll().trimmed()).toUInt(&ok, 0);
    return ok && (flags & 0x1u);
}

bool bluetoothPowered()
{
    QProcess p;
    p.start(QStringLiteral("bluetoothctl"), {QStringLiteral("show")});
    if (!p.waitForFinished(1200) || p.exitStatus() != QProcess::NormalExit)
        return false;
    const QByteArray out = p.readAllStandardOutput();
    return out.contains("Powered: yes");
}

bool bluetoothConnected()
{
    // BlueZ 5.54 无 `devices Connected`（Too many arguments）。
    // 用 paired-devices + info；ACL 仅在 Paired:yes 时算已连接。
    auto devicePairedAndConnected = [](const QString &addr) -> bool {
        if (addr.size() != 17)
            return false;
        QProcess info;
        info.start(QStringLiteral("bluetoothctl"), {QStringLiteral("info"), addr});
        if (!(info.waitForFinished(1500) && info.exitStatus() == QProcess::NormalExit))
            return false;
        const QByteArray iout = info.readAllStandardOutput();
        return iout.contains("Paired: yes") && iout.contains("Connected: yes");
    };

    QProcess bt;
    bt.start(QStringLiteral("bluetoothctl"), {QStringLiteral("paired-devices")});
    if (bt.waitForFinished(1200) && bt.exitStatus() == QProcess::NormalExit) {
        const QString out = QString::fromUtf8(bt.readAllStandardOutput());
        for (const QString &line : out.split(QLatin1Char('\n'))) {
            const QString t = line.trimmed();
            if (!t.startsWith(QStringLiteral("Device ")))
                continue;
            if (devicePairedAndConnected(t.section(QLatin1Char(' '), 1, 1).trimmed()))
                return true;
        }
    }

    QProcess hc;
    hc.start(QStringLiteral("hcitool"), {QStringLiteral("con")});
    if (!(hc.waitForFinished(1200) && hc.exitStatus() == QProcess::NormalExit))
        return false;
    const QRegularExpression macRe(QStringLiteral("([0-9A-Fa-f:]{17})"));
    for (const QString &line : QString::fromUtf8(hc.readAllStandardOutput()).split(QLatin1Char('\n'))) {
        if (!line.contains(QStringLiteral("ACL")) && !line.contains(QStringLiteral("SCO")))
            continue;
        const auto m = macRe.match(line);
        if (!m.hasMatch())
            continue;
        const QString addr = m.captured(1).toUpper();
        if (devicePairedAndConnected(addr))
            return true;
        // ACL 已建立时 bluez Connected 可能短暂抖动，仍视为已连接
        if (line.contains(QStringLiteral("AUTH")) || line.contains(QStringLiteral("ENCRYPT")))
            return true;
    }
    return false;
}

LinuxLinkSnapshot queryLinuxLink(bool wifiOn)
{
    LinuxLinkSnapshot out;
    queryPowerSupply(&out);
    // 无 battery/mains 节点时视为车机直供电
    if (out.battery < 0)
        out.powerPlugged = true;
    const QString iface = linuxWifiIface();
    out.wifiRadio = wifiOn && wifiIfaceUp(iface);
    out.bluetoothLive = bluetoothPowered();
    out.bluetoothConnected = out.bluetoothLive && bluetoothConnected();
    if (!out.wifiRadio)
        return out;

    auto takeSsid = [&out](const QString &ssid) {
        const QString s = ssid.trimmed();
        if (!s.isEmpty() && s != QLatin1String("off/any") && s != QLatin1String("(none)"))
            out.wifiName = s;
    };

    // Prefer nl80211 / wpa_supplicant; iwgetid often fails on Broadcom (no WEXT).
    {
        QProcess link;
        link.start(QStringLiteral("iw"), {QStringLiteral("dev"), iface, QStringLiteral("link")});
        if (link.waitForFinished(1500)) {
            const QString text = QString::fromUtf8(link.readAllStandardOutput());
            for (const QString &line : text.split(QLatin1Char('\n'))) {
                const QString t = line.trimmed();
                if (t.startsWith(QStringLiteral("SSID:")))
                    takeSsid(t.mid(5));
                else if (t.startsWith(QStringLiteral("signal:"))) {
                    const QString num = t.mid(7).trimmed().split(QLatin1Char(' ')).value(0);
                    bool ok = false;
                    const int dbm = num.toInt(&ok);
                    if (ok) {
                        if (dbm >= -55)
                            out.wifiSignal = 4;
                        else if (dbm >= -70)
                            out.wifiSignal = 3;
                        else if (dbm >= -80)
                            out.wifiSignal = 2;
                        else
                            out.wifiSignal = 1;
                    }
                }
            }
        }
    }
    if (out.wifiName.isEmpty()) {
        QProcess st;
        st.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("status")});
        if (st.waitForFinished(1500)) {
            const QString status = QString::fromUtf8(st.readAllStandardOutput());
            if (status.contains(QStringLiteral("wpa_state=COMPLETED"))
                || status.contains(QStringLiteral("ssid="))) {
                for (const QString &line : status.split(QLatin1Char('\n'))) {
                    if (line.startsWith(QStringLiteral("ssid="))) {
                        takeSsid(line.mid(5));
                        break;
                    }
                }
            }
        }
    }
    if (out.wifiName.isEmpty()) {
        QProcess iw;
        iw.start(QStringLiteral("iwgetid"), {iface, QStringLiteral("-r")});
        if (iw.waitForFinished(800) && iw.exitCode() == 0)
            takeSsid(QString::fromUtf8(iw.readAllStandardOutput()));
    }
    QFile wireless(QStringLiteral("/proc/net/wireless"));
    if (out.wifiSignal == 0 && wireless.open(QIODevice::ReadOnly)) {
        const QList<QByteArray> lines = wireless.readAll().split('\n');
        const QByteArray needle = iface.toUtf8();
        for (const QByteArray &line : lines) {
            if (!line.contains(':') || line.startsWith("Inter") || line.startsWith(" face"))
                continue;
            if (!needle.isEmpty() && !line.contains(needle))
                continue;
            const QByteArrayList cols = line.simplified().split(' ');
            if (cols.size() < 4)
                continue;
            QByteArray qualityToken = cols.at(2);
            if (qualityToken.endsWith('.'))
                qualityToken.chop(1);
            bool ok = false;
            const double quality = qualityToken.toDouble(&ok);
            if (!ok)
                continue;
            if (quality >= 55)
                out.wifiSignal = 4;
            else if (quality >= 40)
                out.wifiSignal = 3;
            else if (quality >= 25)
                out.wifiSignal = 2;
            else if (quality > 0)
                out.wifiSignal = 1;
            break;
        }
    }
    if (!out.wifiName.isEmpty() && out.wifiSignal == 0)
        out.wifiSignal = 3;
    if (out.wifiName.isEmpty())
        out.wifiSignal = 0;
    return out;
}

}
#endif

SystemState::SystemState(QObject *parent)
    : QObject(parent)
{
    QSettings settings;
    m_autoTheme = settings.value(QStringLiteral("autoTheme"), true).toBool();
    m_manualDark = settings.value(QStringLiteral("manualDark"), false).toBool();
    m_brightness = qBound(0.15, settings.value(QStringLiteral("brightness"), 0.85).toReal(), 1.0);
    m_volume = qBound(0.0, settings.value(QStringLiteral("volume"), 0.5).toReal(), 1.0);
    m_bluetooth = settings.value(QStringLiteral("bluetooth"), true).toBool();
    m_wifi = settings.value(QStringLiteral("wifi"), true).toBool();
    m_wifiSavedSsid = settings.value(QStringLiteral("wifiSsid")).toString();
    m_wifiSavedPassword = settings.value(QStringLiteral("wifiPassword")).toString();
    if (m_wifiSavedSsid.isEmpty() || m_wifiSavedPassword.isEmpty()) {
        settings.beginGroup(QStringLiteral("carplay"));
        if (m_wifiSavedSsid.isEmpty())
            m_wifiSavedSsid = settings.value(QStringLiteral("wifiSsid")).toString();
        if (m_wifiSavedPassword.isEmpty())
            m_wifiSavedPassword = settings.value(QStringLiteral("wifiPassword")).toString();
        settings.endGroup();
        if (!m_wifiSavedSsid.isEmpty())
            settings.setValue(QStringLiteral("wifiSsid"), m_wifiSavedSsid);
        if (!m_wifiSavedPassword.isEmpty())
            settings.setValue(QStringLiteral("wifiPassword"), m_wifiSavedPassword);
    }
    if (m_wifiSavedSsid == QLatin1String("已连接") || m_wifiSavedSsid == QLatin1String("未连接")) {
        m_wifiSavedSsid.clear();
        settings.setValue(QStringLiteral("wifiSsid"), m_wifiSavedSsid);
    }
    m_developerMode = settings.value(QStringLiteral("developerMode"), false).toBool();
    m_weatherFxEnabled = settings.value(QStringLiteral("weatherFxEnabled"), false).toBool();
    m_lockTimeout = settings.value(QStringLiteral("lockTimeout"), 5).toInt();
    if (m_lockTimeout < 0)
        m_lockTimeout = 0;
    m_dark = m_autoTheme ? nightNow() : m_manualDark;
    m_time = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss"));
    m_bluetoothLive = m_bluetooth;
    m_wifiRadio = m_wifi;
    m_timer.setInterval(1000);
    connect(&m_timer, &QTimer::timeout, this, &SystemState::updateTime);
    m_timer.start();
    m_linkTimer.setInterval(10000);
    connect(&m_linkTimer, &QTimer::timeout, this, &SystemState::refreshLink);
    m_linkTimer.start();
    QTimer::singleShot(800, this, &SystemState::refreshLink);
#if defined(Q_OS_LINUX)
    LinuxBacklight::apply(m_brightness);
    const qreal hwVol = LinuxAlsaVolume::read();
    if (hwVol >= 0.0)
        m_volume = hwVol;
    LinuxAlsaVolume::apply(m_volume);
    const bool wifiOn = m_wifi;
    const bool btOn = m_bluetooth;
    const QString savedSsid = m_wifiSavedSsid;
    const QString savedPass = m_wifiSavedPassword;
    QTimer::singleShot(0, this, [wifiOn, btOn]() {
        runQuiet(QStringLiteral("ip"),
                 {QStringLiteral("link"), QStringLiteral("set"), linuxWifiIface(),
                  wifiOn ? QStringLiteral("up") : QStringLiteral("down")});
        if (btOn) {
            runQuiet(QStringLiteral("hciconfig"), {QStringLiteral("hci0"), QStringLiteral("up")});
            runQuiet(QStringLiteral("hciconfig"), {QStringLiteral("hci0"), QStringLiteral("piscan")});
            runQuiet(QStringLiteral("hciconfig"),
                     {QStringLiteral("hci0"), QStringLiteral("lm"), QStringLiteral("MASTER,ACCEPT")});
            runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("on")});
            runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("pairable"), QStringLiteral("on")});
            runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("discoverable"), QStringLiteral("on")});
        } else {
            runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("off")});
        }
        if (wifiOn) {
            runQuiet(QStringLiteral("iw"),
                     {linuxWifiIface(), QStringLiteral("set"), QStringLiteral("power_save"),
                      QStringLiteral("off")});
        }
    });
    if (wifiOn) {
        const auto tryWifi = [this, savedSsid, savedPass]() {
            if (!m_wifi || !m_wifiName.isEmpty() || m_wifiJoinBusy.load())
                return;
            (void)QtConcurrent::run([this, savedSsid, savedPass]() {
                const QString iface = linuxWifiIface();
                runQuiet(QStringLiteral("ip"),
                         {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
                runQuiet(QStringLiteral("iw"),
                         {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
                QProcess chk;
                chk.start(QStringLiteral("wpa_cli"),
                          {QStringLiteral("-i"), iface, QStringLiteral("status")});
                if (chk.waitForFinished(1200) && chk.exitStatus() == QProcess::NormalExit
                    && chk.readAllStandardOutput().contains("wpa_state=COMPLETED")) {
                    QMetaObject::invokeMethod(this, [this]() { refreshLink(); }, Qt::QueuedConnection);
                    return;
                }
                if (!savedSsid.isEmpty() && !savedPass.isEmpty()) {
                    QMetaObject::invokeMethod(this, [this, savedSsid, savedPass]() {
                        if (!m_wifi || !m_wifiName.isEmpty() || m_wifiJoinBusy.load())
                            return;
                        connectWifi(savedSsid, savedPass);
                    }, Qt::QueuedConnection);
                    return;
                }
                if (!QFile::exists(QStringLiteral("/etc/wpa_supplicant.conf")))
                    return;
                runQuiet(QStringLiteral("killall"), {QStringLiteral("-q"), QStringLiteral("wpa_supplicant")});
                QProcess wpa;
                wpa.start(QStringLiteral("wpa_supplicant"),
                          {QStringLiteral("-B"), QStringLiteral("-i"), iface,
                           QStringLiteral("-c"), QStringLiteral("/etc/wpa_supplicant.conf"),
                           QStringLiteral("-D"), QStringLiteral("nl80211,wext")});
                wpa.waitForFinished(3000);
                QProcess dhcp;
                dhcp.start(QStringLiteral("udhcpc"),
                           {QStringLiteral("-i"), iface, QStringLiteral("-n"), QStringLiteral("-q"),
                            QStringLiteral("-t"), QStringLiteral("6")});
                dhcp.waitForFinished(15000);
                QMetaObject::invokeMethod(this, [this]() { refreshLink(); }, Qt::QueuedConnection);
            });
        };
        QTimer::singleShot(2000, this, tryWifi);
        QTimer::singleShot(6000, this, tryWifi);
        QTimer::singleShot(12000, this, tryWifi);
    }
#endif
}

qreal SystemState::brightness() const
{
    return m_brightness;
}

void SystemState::setBrightness(qreal value)
{
    value = qBound(0.15, value, 1.0);
    if (qFuzzyCompare(m_brightness, value))
        return;
    m_brightness = value;
    QSettings().setValue(QStringLiteral("brightness"), m_brightness);
#if defined(Q_OS_LINUX)
    LinuxBacklight::apply(m_brightness);
#endif
    emit brightnessChanged();
}

qreal SystemState::volume() const
{
    return m_volume;
}

void SystemState::setVolume(qreal value)
{
    value = qBound(0.0, value, 1.0);
    if (qFuzzyCompare(m_volume, value))
        return;
    m_volume = value;
    QSettings().setValue(QStringLiteral("volume"), m_volume);
#if defined(Q_OS_LINUX)
    LinuxAlsaVolume::apply(m_volume);
#endif
    emit volumeChanged();
}

bool SystemState::bluetooth() const
{
    return m_bluetooth;
}

bool SystemState::bluetoothLive() const
{
    return m_bluetoothLive;
}

bool SystemState::bluetoothConnected() const
{
    return m_bluetoothConnected;
}

bool SystemState::wifiRadio() const
{
    return m_wifiRadio;
}

void SystemState::setBluetooth(bool value)
{
    if (m_bluetooth == value)
        return;
    m_bluetooth = value;
    QSettings().setValue(QStringLiteral("bluetooth"), m_bluetooth);
#if defined(Q_OS_LINUX)
    if (m_bluetooth) {
        runQuiet(QStringLiteral("hciconfig"), {QStringLiteral("hci0"), QStringLiteral("up")});
        runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("on")});
        runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("pairable"), QStringLiteral("on")});
    } else {
        runQuiet(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("off")});
    }
#endif
    if (m_bluetoothLive != m_bluetooth) {
        m_bluetoothLive = m_bluetooth;
        emit bluetoothLiveChanged();
    }
    if (!m_bluetooth && m_bluetoothConnected) {
        m_bluetoothConnected = false;
        emit bluetoothConnectedChanged();
    }
    emit bluetoothChanged();
}

bool SystemState::wifi() const
{
    return m_wifi;
}

QString SystemState::wifiName() const
{
    return m_wifiName;
}

int SystemState::wifiSignal() const
{
    return m_wifiSignal;
}

bool SystemState::wifiBusy() const
{
    return m_wifiBusy;
}

QString SystemState::wifiJoinStatus() const
{
    return m_wifiJoinStatus;
}

QString SystemState::wifiSavedSsid() const
{
    return m_wifiSavedSsid;
}

QString SystemState::wifiSavedPassword() const
{
    return m_wifiSavedPassword;
}

QVariantList SystemState::wifiNetworks() const
{
    return m_wifiNetworks;
}

int SystemState::battery() const
{
    return m_battery;
}

bool SystemState::powerPlugged() const
{
    return m_powerPlugged;
}

void SystemState::applyWifiNetworks(const QVariantList &networks)
{
    m_wifiScanBusy = false;
    m_wifiNetworks = networks;
    emit wifiNetworksChanged();
    if (m_wifiJoinStatus.contains(QStringLiteral("扫描")))
        setWifiJoinStatus(networks.isEmpty() ? QStringLiteral("未发现热点")
                                             : QStringLiteral("发现 %1 个热点").arg(networks.size()));
}

void SystemState::scanWifi()
{
#if defined(Q_OS_LINUX)
    if (m_wifiScanBusy.exchange(true))
        return;
    if (!m_wifi)
        setWifi(true);
    setWifiJoinStatus(QStringLiteral("正在扫描…"));
    (void)QtConcurrent::run([this]() {
        const QString iface = linuxWifiIface();
        runQuiet(QStringLiteral("ip"), {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
        QProcess check;
        check.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("ping")});
        check.waitForFinished(800);
        if (check.exitCode() != 0) {
            QProcess wpa;
            wpa.start(QStringLiteral("wpa_supplicant"),
                      {QStringLiteral("-B"), QStringLiteral("-i"), iface,
                       QStringLiteral("-c"), QStringLiteral("/etc/wpa_supplicant.conf"),
                       QStringLiteral("-D"), QStringLiteral("nl80211,wext")});
            wpa.waitForFinished(2000);
        }
        runQuiet(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("scan")});
        QThread::msleep(3500);
        QProcess res;
        res.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("scan_results")});
        res.waitForFinished(2000);
        const QString out = QString::fromUtf8(res.readAllStandardOutput());
        QVariantList networks;
        QSet<QString> seen;
        const QStringList lines = out.split('\n');
        for (int i = 1; i < lines.size(); ++i) {
            const QString line = lines.at(i).trimmed();
            if (line.isEmpty())
                continue;
            const QStringList cols = line.split('\t');
            if (cols.size() < 5)
                continue;
            QString ssid = cols.at(4).trimmed();
            if (ssid.isEmpty() || ssid.startsWith(QLatin1Char('\\')) || seen.contains(ssid))
                continue;
            seen.insert(ssid);
            bool ok = false;
            const int level = cols.at(2).toInt(&ok);
            QVariantMap row;
            row.insert(QStringLiteral("ssid"), ssid);
            row.insert(QStringLiteral("signal"), ok ? level : -100);
            row.insert(QStringLiteral("secure"), cols.at(3).contains(QStringLiteral("PSK"))
                                                     || cols.at(3).contains(QStringLiteral("SAE")));
            networks.append(row);
        }
        std::sort(networks.begin(), networks.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value(QStringLiteral("signal")).toInt()
                > b.toMap().value(QStringLiteral("signal")).toInt();
        });
        QMetaObject::invokeMethod(this, "applyWifiNetworks", Qt::QueuedConnection,
                                  Q_ARG(QVariantList, networks));
    });
#else
    applyWifiNetworks({});
#endif
}

void SystemState::setWifiJoinStatus(const QString &text)
{
    if (m_wifiJoinStatus == text)
        return;
    m_wifiJoinStatus = text;
    emit wifiJoinStatusChanged();
}

void SystemState::finishWifiJoin(bool ok, const QString &detail)
{
    m_wifiJoinBusy = false;
    if (m_wifiBusy) {
        m_wifiBusy = false;
        emit wifiBusyChanged();
    }
    if (ok)
        m_wifiReconnectFailCount = 0;
    else
        ++m_wifiReconnectFailCount;
    setWifiJoinStatus(detail);
    refreshLink();
    if (ok) {
        QTimer::singleShot(800, this, &SystemState::syncNetworkTime);
        QTimer::singleShot(1200, this, &SystemState::refreshLink);
    }
}

void SystemState::syncNetworkTime()
{
#if defined(Q_OS_LINUX)
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    if (nowMs - m_lastTimeSyncMs < 60 * 1000)
        return;
    if (m_wifiName.isEmpty() && !m_wifiRadio)
        return;
    if (m_timeSyncBusy.exchange(true))
        return;
    m_lastTimeSyncMs = nowMs;
    (void)QtConcurrent::run([this]() {
        QNetworkAccessManager nam;
        QNetworkRequest req(QUrl(QStringLiteral("http://www.baidu.com")));
        req.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
        req.setTransferTimeout(5000);
        QNetworkReply *reply = nam.head(req);
        QEventLoop loop;
        QObject::connect(reply, &QNetworkReply::finished, &loop, &QEventLoop::quit);
        QTimer::singleShot(6000, &loop, &QEventLoop::quit);
        loop.exec();
        const QByteArray dateHdr = reply->rawHeader("Date");
        reply->deleteLater();
        bool ok = false;
        if (!dateHdr.isEmpty()) {
            const QDateTime dt = QDateTime::fromString(QString::fromLatin1(dateHdr), Qt::RFC2822Date);
            if (dt.isValid()) {
                const qint64 epoch = dt.toUTC().toSecsSinceEpoch();
                QProcess p;
                p.start(QStringLiteral("date"),
                        {QStringLiteral("-u"), QStringLiteral("-s"),
                         QStringLiteral("@%1").arg(epoch)});
                p.waitForFinished(2000);
                ok = p.exitStatus() == QProcess::NormalExit && p.exitCode() == 0;
            }
        }
        m_timeSyncBusy = false;
        if (ok)
            QMetaObject::invokeMethod(this, "updateTime", Qt::QueuedConnection);
    });
#else
    Q_UNUSED(this);
#endif
}

void SystemState::connectWifi(const QString &ssid, const QString &password)
{
    const QString ss = ssid.trimmed();
    QString pass = password;
    if (ss.isEmpty() || ss == QLatin1String("已连接") || ss == QLatin1String("未连接")) {
        setWifiJoinStatus(QStringLiteral("请输入 WiFi 名称"));
        return;
    }
    if (pass.isEmpty() && ss == m_wifiSavedSsid)
        pass = m_wifiSavedPassword;
    if (pass.isEmpty())
        pass = QSettings().value(QStringLiteral("wifiPassword")).toString();
    if (pass.size() > 0 && pass.size() < 8) {
        setWifiJoinStatus(QStringLiteral("密码至少 8 位"));
        return;
    }
    if (pass.isEmpty()) {
        setWifiJoinStatus(QStringLiteral("缺密码，未改写配置"));
        return;
    }
    if (m_wifiJoinBusy.exchange(true))
        return;

    if (ss != m_wifiSavedSsid || pass != m_wifiSavedPassword) {
        m_wifiSavedSsid = ss;
        m_wifiSavedPassword = pass;
        QSettings s;
        s.setValue(QStringLiteral("wifiSsid"), m_wifiSavedSsid);
        s.setValue(QStringLiteral("wifiPassword"), m_wifiSavedPassword);
        emit wifiCredsChanged();
    }

    if (!m_wifi)
        setWifi(true);
    if (!m_wifiBusy) {
        m_wifiBusy = true;
        emit wifiBusyChanged();
    }
    setWifiJoinStatus(QStringLiteral("正在连接 %1…").arg(ss));

#if defined(Q_OS_LINUX)
    (void)QtConcurrent::run([this, ss, pass]() {
        const QString iface = linuxWifiIface();
        runQuiet(QStringLiteral("killall"), {QStringLiteral("-q"), QStringLiteral("wpa_supplicant")});
        runQuiet(QStringLiteral("ip"), {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
        runQuiet(QStringLiteral("iw"), {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
        runQuiet(QStringLiteral("iwconfig"), {iface, QStringLiteral("power"), QStringLiteral("off")});

        QByteArray body;
        {
            QProcess gen;
            gen.start(QStringLiteral("wpa_passphrase"), {ss, pass});
            gen.waitForFinished(3000);
            body = gen.readAllStandardOutput();
            if (gen.exitStatus() != QProcess::NormalExit || gen.exitCode() != 0 || body.isEmpty()) {
                QByteArray escSsid = ss.toUtf8();
                escSsid.replace('\\', "\\\\");
                escSsid.replace('"', "\\\"");
                QByteArray escPsk = pass.toUtf8();
                escPsk.replace('\\', "\\\\");
                escPsk.replace('"', "\\\"");
                body = "network={\n  ssid=\"" + escSsid + "\"\n  psk=\"" + escPsk + "\"\n  key_mgmt=WPA-PSK\n}\n";
            }
        }

        QDir().mkpath(QStringLiteral("/var/run/wpa_supplicant"));
        runQuiet(QStringLiteral("chattr"), {QStringLiteral("-i"), QStringLiteral("/etc/wpa_supplicant.conf")});
        QFile conf(QStringLiteral("/etc/wpa_supplicant.conf"));
        if (!conf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            QMetaObject::invokeMethod(this, "finishWifiJoin", Qt::QueuedConnection,
                                      Q_ARG(bool, false), Q_ARG(QString, QStringLiteral("无法写入配置")));
            return;
        }
        conf.write("ctrl_interface=/var/run/wpa_supplicant\nap_scan=1\nupdate_config=0\nbgscan=\"\"\n\n");
        conf.write(body);
        conf.close();
        runQuiet(QStringLiteral("chattr"), {QStringLiteral("+i"), QStringLiteral("/etc/wpa_supplicant.conf")});

        QProcess wpa;
        wpa.start(QStringLiteral("wpa_supplicant"),
                  {QStringLiteral("-B"), QStringLiteral("-i"), iface,
                   QStringLiteral("-c"), QStringLiteral("/etc/wpa_supplicant.conf"),
                   QStringLiteral("-D"), QStringLiteral("nl80211,wext")});
        wpa.waitForFinished(3000);

        bool associated = false;
        QString joined;
        for (int i = 0; i < 30; ++i) {
            runQuiet(QStringLiteral("iw"), {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
            QProcess st;
            st.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("status")});
            st.waitForFinished(1000);
            const QString out = QString::fromUtf8(st.readAllStandardOutput());
            if (out.contains(QStringLiteral("wpa_state=COMPLETED"))) {
                associated = true;
                for (const QString &line : out.split('\n')) {
                    if (line.startsWith(QStringLiteral("ssid="))) {
                        joined = line.mid(5).trimmed();
                        break;
                    }
                }
                break;
            }
            QThread::msleep(1000);
        }

        if (!associated) {
            QMetaObject::invokeMethod(this, "finishWifiJoin", Qt::QueuedConnection,
                                      Q_ARG(bool, false), Q_ARG(QString, QStringLiteral("连接失败")));
            return;
        }

        runQuiet(QStringLiteral("iw"), {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
        QProcess dhcp;
        dhcp.start(QStringLiteral("udhcpc"),
                   {QStringLiteral("-i"), iface, QStringLiteral("-n"), QStringLiteral("-q"),
                    QStringLiteral("-t"), QStringLiteral("8")});
        dhcp.waitForFinished(20000);
        const QString name = joined.isEmpty() ? ss : joined;
        QMetaObject::invokeMethod(this, "finishWifiJoin", Qt::QueuedConnection,
                                  Q_ARG(bool, true), Q_ARG(QString, QStringLiteral("已连接 %1").arg(name)));
    });
#else
    QMetaObject::invokeMethod(this, "finishWifiJoin", Qt::QueuedConnection,
                              Q_ARG(bool, false), Q_ARG(QString, QStringLiteral("当前平台不支持")));
#endif
}

void SystemState::setWifi(bool value)
{
    if (m_wifi == value)
        return;
    m_wifi = value;
    QSettings().setValue(QStringLiteral("wifi"), m_wifi);
#if defined(Q_OS_LINUX)
    runQuiet(QStringLiteral("ip"),
             {QStringLiteral("link"), QStringLiteral("set"), linuxWifiIface(),
              m_wifi ? QStringLiteral("up") : QStringLiteral("down")});
    if (!m_wifi)
        runQuiet(QStringLiteral("killall"), {QStringLiteral("-q"), QStringLiteral("wpa_supplicant")});
#endif
    if (m_wifi) {
        m_wifiReconnectFailCount = 0;
        m_lastWifiReconnectMs = 0;
    }
    emit wifiChanged();
    refreshLink();
}

bool SystemState::developerMode() const
{
    return m_developerMode;
}

void SystemState::setDeveloperMode(bool value)
{
    if (m_developerMode == value)
        return;
    m_developerMode = value;
    QSettings().setValue(QStringLiteral("developerMode"), value);
    emit developerModeChanged();
}

bool SystemState::weatherFxEnabled() const
{
    return m_weatherFxEnabled;
}

void SystemState::setWeatherFxEnabled(bool value)
{
    if (m_weatherFxEnabled == value)
        return;
    m_weatherFxEnabled = value;
    QSettings().setValue(QStringLiteral("weatherFxEnabled"), value);
    emit weatherFxEnabledChanged();
}

int SystemState::lockTimeout() const
{
    return m_lockTimeout;
}

void SystemState::setLockTimeout(int minutes)
{
    if (minutes < 0)
        minutes = 0;
    if (m_lockTimeout == minutes)
        return;
    m_lockTimeout = minutes;
    QSettings().setValue(QStringLiteral("lockTimeout"), m_lockTimeout);
    emit lockTimeoutChanged();
}

QString SystemState::appVersion() const
{
    return UpdateService::readInstalledVersion();
}

void SystemState::unlockDeveloper()
{
    ++m_devTaps;
    if (m_devTaps < 7)
        return;
    m_devTaps = 0;
    setDeveloperMode(true);
}

QVariant SystemState::pref(const QString &key, const QVariant &fallback) const
{
    return QSettings().value(key, fallback);
}

void SystemState::setPref(const QString &key, const QVariant &value)
{
    QSettings().setValue(key, value);
}

QString SystemState::time() const
{
    return m_time;
}

void SystemState::updateTime()
{
    const QString now = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss"));
    if (now != m_time) {
        m_time = now;
        emit timeChanged();
    }
    refreshDark();
}

#ifdef Q_OS_WIN
namespace {

struct WinLinkSnapshot {
    int battery = -1;
    QString wifiName;
    int wifiSignal = 0;
};

WinLinkSnapshot queryWinLink(bool wifiOn)
{
    WinLinkSnapshot out;
    SYSTEM_POWER_STATUS power{};
    if (GetSystemPowerStatus(&power) && power.BatteryLifePercent <= 100)
        out.battery = int(power.BatteryLifePercent);
    if (!wifiOn)
        return out;

    HANDLE wlan = nullptr;
    DWORD version = 0;
    if (WlanOpenHandle(2, nullptr, &version, &wlan) != ERROR_SUCCESS)
        return out;

    PWLAN_INTERFACE_INFO_LIST list = nullptr;
    if (WlanEnumInterfaces(wlan, nullptr, &list) == ERROR_SUCCESS && list) {
        for (DWORD i = 0; i < list->dwNumberOfItems; ++i) {
            PWLAN_CONNECTION_ATTRIBUTES attr = nullptr;
            DWORD size = 0;
            WLAN_OPCODE_VALUE_TYPE type;
            if (WlanQueryInterface(wlan, &list->InterfaceInfo[i].InterfaceGuid,
                    wlan_intf_opcode_current_connection, nullptr, &size,
                    reinterpret_cast<PVOID *>(&attr), &type) != ERROR_SUCCESS || !attr)
                continue;
            if (attr->isState == wlan_interface_state_connected) {
                const DOT11_SSID &ssid = attr->wlanAssociationAttributes.dot11Ssid;
                out.wifiName = QString::fromUtf8(reinterpret_cast<const char *>(ssid.ucSSID), int(ssid.uSSIDLength));
                const ULONG q = attr->wlanAssociationAttributes.wlanSignalQuality;
                if (q >= 76)
                    out.wifiSignal = 4;
                else if (q >= 51)
                    out.wifiSignal = 3;
                else if (q >= 26)
                    out.wifiSignal = 2;
                else if (q > 0)
                    out.wifiSignal = 1;
            }
            WlanFreeMemory(attr);
            if (!out.wifiName.isEmpty())
                break;
        }
        WlanFreeMemory(list);
    }
    WlanCloseHandle(wlan, nullptr);
    return out;
}

}
#endif

void SystemState::maybeWifiReconnect()
{
#if defined(Q_OS_LINUX)
    if (!m_wifi || m_wifiJoinBusy.load() || m_wifiSavedSsid.isEmpty())
        return;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    const int waitMs = qMin(60000, 10000 * (1 << qMin(m_wifiReconnectFailCount, 2)));
    if (now - m_lastWifiReconnectMs < waitMs)
        return;
    m_lastWifiReconnectMs = now;
    setWifiJoinStatus(QStringLiteral("断线重连…"));
    (void)QtConcurrent::run([this]() {
        const QString iface = linuxWifiIface();
        runQuiet(QStringLiteral("ip"),
                 {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
        runQuiet(QStringLiteral("iw"),
                 {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
        QProcess check;
        check.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("ping")});
        check.waitForFinished(800);
        if (check.exitCode() != 0) {
            QProcess wpa;
            wpa.start(QStringLiteral("wpa_supplicant"),
                      {QStringLiteral("-B"), QStringLiteral("-i"), iface,
                       QStringLiteral("-c"), QStringLiteral("/etc/wpa_supplicant.conf"),
                       QStringLiteral("-D"), QStringLiteral("nl80211,wext")});
            wpa.waitForFinished(2000);
        }
        runQuiet(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("reassociate")});
        runQuiet(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("reconnect")});
        QThread::msleep(4000);
        QProcess st;
        st.start(QStringLiteral("wpa_cli"), {QStringLiteral("-i"), iface, QStringLiteral("status")});
        const bool ok = st.waitForFinished(1200)
            && st.readAllStandardOutput().contains("wpa_state=COMPLETED");
        if (ok) {
            runQuiet(QStringLiteral("iw"),
                     {iface, QStringLiteral("set"), QStringLiteral("power_save"), QStringLiteral("off")});
        }
        QMetaObject::invokeMethod(this, [this, ok]() {
            if (ok) {
                m_wifiReconnectFailCount = 0;
                setWifiJoinStatus(QStringLiteral("已重连"));
            } else {
                ++m_wifiReconnectFailCount;
                setWifiJoinStatus(QStringLiteral("软重连未完成"));
            }
            refreshLink();
        }, Qt::QueuedConnection);
    });
#else
    Q_UNUSED(this);
#endif
}

void SystemState::applyLinkResults(int battery, bool powerPlugged, const QString &name, int signal,
                                   bool wifiRadio, bool btLive, bool btConnected)
{
    m_linkBusy = false;
    const bool hadName = !m_wifiName.isEmpty();
    QString wifiName = name.trimmed();
    if (wifiName == QLatin1String("已连接") || wifiName == QLatin1String("未连接"))
        wifiName.clear();
    const bool linked = !wifiName.isEmpty();
    if (wifiName != m_wifiName) {
        m_wifiName = wifiName;
        emit wifiNameChanged();
    }
    if (linked && m_wifiName != m_wifiSavedSsid && !m_wifiSavedPassword.isEmpty()) {
        m_wifiSavedSsid = m_wifiName;
        QSettings s;
        s.setValue(QStringLiteral("wifiSsid"), m_wifiSavedSsid);
        emit wifiCredsChanged();
    }
    if (signal != m_wifiSignal) {
        m_wifiSignal = signal;
        emit wifiSignalChanged();
    }
    if (wifiRadio != m_wifiRadio) {
        m_wifiRadio = wifiRadio;
        emit wifiRadioChanged();
    }
    if (btLive != m_bluetoothLive) {
        m_bluetoothLive = btLive;
        emit bluetoothLiveChanged();
    }
    if (btConnected != m_bluetoothConnected) {
        m_bluetoothConnected = btConnected;
        emit bluetoothConnectedChanged();
    }
    if (powerPlugged != m_powerPlugged) {
        m_powerPlugged = powerPlugged;
        emit powerPluggedChanged();
    }
    if (battery != m_battery) {
        m_battery = battery;
        emit batteryChanged();
    }
    if (!hadName && !m_wifiName.isEmpty())
        QTimer::singleShot(500, this, &SystemState::syncNetworkTime);
    if (linked)
        m_wifiReconnectFailCount = 0;
    else if (m_wifi)
        maybeWifiReconnect();
}

void SystemState::refreshLink()
{
#ifdef Q_OS_WIN
    if (m_linkBusy.exchange(true))
        return;
    const bool wifiOn = m_wifi;
    const bool btOn = m_bluetooth;
    (void)QtConcurrent::run([this, wifiOn, btOn]() {
        const WinLinkSnapshot snap = queryWinLink(wifiOn);
        QMetaObject::invokeMethod(this, "applyLinkResults", Qt::QueuedConnection,
                                Q_ARG(int, snap.battery), Q_ARG(bool, snap.battery >= 0),
                                Q_ARG(QString, snap.wifiName), Q_ARG(int, snap.wifiSignal),
                                Q_ARG(bool, wifiOn), Q_ARG(bool, btOn), Q_ARG(bool, btOn));
    });
#elif defined(Q_OS_LINUX)
    if (m_linkBusy.exchange(true))
        return;
    const bool wifiOn = m_wifi;
    (void)QtConcurrent::run([this, wifiOn]() {
        const LinuxLinkSnapshot snap = queryLinuxLink(wifiOn);
        QMetaObject::invokeMethod(this, "applyLinkResults", Qt::QueuedConnection,
                                  Q_ARG(int, snap.battery), Q_ARG(bool, snap.powerPlugged),
                                  Q_ARG(QString, snap.wifiName), Q_ARG(int, snap.wifiSignal),
                                  Q_ARG(bool, snap.wifiRadio), Q_ARG(bool, snap.bluetoothLive),
                                  Q_ARG(bool, snap.bluetoothConnected));
    });
#else
    const int signal = m_wifi ? 4 : 0;
    applyLinkResults(m_battery, m_powerPlugged, m_wifiName, signal, m_wifi, m_bluetooth, false);
#endif
}

bool SystemState::autoTheme() const
{
    return m_autoTheme;
}

void SystemState::setAutoTheme(bool value)
{
    if (m_autoTheme == value)
        return;
    m_autoTheme = value;
    QSettings().setValue(QStringLiteral("autoTheme"), value);
    emit autoThemeChanged();
    refreshDark();
}

bool SystemState::manualDark() const
{
    return m_manualDark;
}

void SystemState::setManualDark(bool value)
{
    if (m_manualDark == value)
        return;
    m_manualDark = value;
    QSettings().setValue(QStringLiteral("manualDark"), value);
    emit manualDarkChanged();
    refreshDark();
}

bool SystemState::dark() const
{
    return m_dark;
}

QString SystemState::page() const
{
    return m_dark ? QStringLiteral("#000000") : QStringLiteral("#F2F2F7");
}

QString SystemState::card() const
{
    return m_dark ? QStringLiteral("#CC2C2C2E") : QStringLiteral("#E6FFFFFF");
}

QString SystemState::ink() const
{
    return m_dark ? QStringLiteral("#FFFFFF") : QStringLiteral("#000000");
}

QString SystemState::secondary() const
{
    return m_dark ? QStringLiteral("#98989D") : QStringLiteral("#8E8E93");
}

QString SystemState::fill() const
{
    return m_dark ? QStringLiteral("#3D3A3A3C") : QStringLiteral("#33767680");
}

QString SystemState::highlight() const
{
    return selected();
}

QString SystemState::tint() const
{
    return m_dark ? QStringLiteral("#0A84FF") : QStringLiteral("#007AFF");
}

QString SystemState::separator() const
{
    return m_dark ? QStringLiteral("#40FFFFFF") : QStringLiteral("#29000000");
}

QString SystemState::selected() const
{
    return m_dark ? QStringLiteral("#330A84FF") : QStringLiteral("#1A007AFF");
}

QString SystemState::elevated() const
{
    return m_dark ? QStringLiteral("#E63A3A3C") : QStringLiteral("#F2FFFFFF");
}

QString SystemState::danger() const
{
    return QStringLiteral("#FF3B30");
}

QString SystemState::success() const
{
    return QStringLiteral("#34C759");
}

QString SystemState::warning() const
{
    return QStringLiteral("#FF9500");
}

bool SystemState::nightNow() const
{
    const int hour = QTime::currentTime().hour();
    return hour < 6 || hour >= 18;
}

void SystemState::refreshDark()
{
    const bool next = m_autoTheme ? nightNow() : m_manualDark;
    if (m_dark == next)
        return;
    m_dark = next;
    emit darkChanged();
}
