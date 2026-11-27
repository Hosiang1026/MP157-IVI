#include "BluetoothMediaHub.hpp"

#include "BluetoothDevices.hpp"

#include <QDateTime>
#include <QMetaObject>
#include <QProcess>
#include <QSettings>
#include <QtConcurrent>

namespace {

QString normalizeMac(QString value)
{
    value = value.trimmed().toUpper().replace(QLatin1Char('-'), QLatin1Char(':'));
    return value;
}

} // namespace

BluetoothMediaHub::BluetoothMediaHub(QObject *parent)
    : QObject(parent)
    , m_status(QStringLiteral("未选择"))
{
    loadSettings();
    // CarPlay 需要独占 RFCOMM；自动重连 A2DP/MAP 会 Device or resource busy
    const bool mediaAuto = !qEnvironmentVariableIsEmpty("IVI_BT_MEDIA_AUTORECONNECT")
        ? qEnvironmentVariableIntValue("IVI_BT_MEDIA_AUTORECONNECT") != 0
        : true;
    m_autoReconnectWanted = mediaAuto
        && (!m_phoneAddress.isEmpty() || !m_activeAddress.isEmpty());
    connect(&m_pairAgent, &BluetoothPairAgent::pendingChanged, this, &BluetoothMediaHub::pairPendingChanged);
    m_timer.setInterval(8000);
    connect(&m_timer, &QTimer::timeout, this, [this]() {
        refresh();
        maybeRuntimeReconnect();
    });
    m_timer.start();
    refresh();
    if (mediaAuto)
        scheduleBootReconnect();
}

QVariantList BluetoothMediaHub::devices() const { return m_devices; }
QString BluetoothMediaHub::activeAddress() const { return m_activeAddress; }
QString BluetoothMediaHub::activeName() const { return m_activeName; }
QString BluetoothMediaHub::phoneAddress() const { return m_phoneAddress; }
QString BluetoothMediaHub::phoneName() const { return m_phoneName; }
QString BluetoothMediaHub::status() const { return m_status; }
bool BluetoothMediaHub::scanning() const { return m_scanning; }
bool BluetoothMediaHub::connecting() const { return m_connecting; }
bool BluetoothMediaHub::pairPending() const { return m_pairAgent.pending(); }
QString BluetoothMediaHub::pairDeviceName() const { return m_pairAgent.deviceName(); }
QString BluetoothMediaHub::pairPasskey() const { return m_pairAgent.passkey(); }

void BluetoothMediaHub::acceptPair()
{
    m_pairAgent.accept();
    setStatus(QStringLiteral("已确认配对"));
    refresh();
}

void BluetoothMediaHub::rejectPair()
{
    m_pairAgent.reject();
    setStatus(QStringLiteral("已拒绝配对"));
}

bool BluetoothMediaHub::deviceConnected(const QString &address) const
{
    const QString mac = normalizeMac(address);
    for (const QVariant &item : m_devices) {
        const QVariantMap map = item.toMap();
        if (normalizeMac(map.value(QStringLiteral("address")).toString()) == mac)
            return map.value(QStringLiteral("connected")).toBool();
    }
    return false;
}

QString BluetoothMediaHub::deviceName(const QString &address) const
{
    const QString mac = normalizeMac(address);
    for (const QVariant &item : m_devices) {
        const QVariantMap map = item.toMap();
        if (normalizeMac(map.value(QStringLiteral("address")).toString()) == mac) {
            const QString name = map.value(QStringLiteral("name")).toString();
            return name.isEmpty() ? mac : name;
        }
    }
    return mac;
}

bool BluetoothMediaHub::activeConnected() const
{
    return deviceConnected(m_activeAddress);
}

bool BluetoothMediaHub::phoneConnected() const
{
    return deviceConnected(m_phoneAddress);
}

void BluetoothMediaHub::setStatus(const QString &status)
{
    if (m_status == status)
        return;
    m_status = status;
    emit statusChanged();
}

void BluetoothMediaHub::loadSettings()
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("btMedia"));
    m_activeAddress = normalizeMac(settings.value(QStringLiteral("activeAddress")).toString());
    m_activeName = settings.value(QStringLiteral("activeName")).toString();
    m_phoneAddress = normalizeMac(settings.value(QStringLiteral("phoneAddress")).toString());
    m_phoneName = settings.value(QStringLiteral("phoneName")).toString();
    settings.endGroup();
}

void BluetoothMediaHub::saveSettings() const
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("btMedia"));
    settings.setValue(QStringLiteral("activeAddress"), m_activeAddress);
    settings.setValue(QStringLiteral("activeName"), m_activeName);
    settings.setValue(QStringLiteral("phoneAddress"), m_phoneAddress);
    settings.setValue(QStringLiteral("phoneName"), m_phoneName);
    settings.endGroup();
}

void BluetoothMediaHub::routePulseBluez(const QString &address) const
{
#ifdef Q_OS_LINUX
    QProcess::execute(QStringLiteral("pactl"),
                      {QStringLiteral("set-card-profile"),
                       QStringLiteral("bluez_card.%1").arg(QString(address).replace(QLatin1Char(':'), QLatin1Char('_'))),
                       QStringLiteral("a2dp_sink")});
#else
    Q_UNUSED(address);
#endif
}

void BluetoothMediaHub::applyDeviceList(const QVariantList &listed)
{
    bool phoneOk = false;
    QString autoAddr;
    QString autoName;
    for (const QVariant &item : listed) {
        const QVariantMap map = item.toMap();
        const QString addr = normalizeMac(map.value(QStringLiteral("address")).toString());
        if (addr.size() != 17)
            continue;
        const bool paired = map.value(QStringLiteral("paired")).toBool();
        const bool connected = map.value(QStringLiteral("connected")).toBool();
        if (addr == m_phoneAddress && connected)
            phoneOk = true;
        if (autoAddr.isEmpty() && paired && connected) {
            autoAddr = addr;
            autoName = map.value(QStringLiteral("name")).toString();
        }
    }
    bool phoneDirty = false;
    if (!phoneOk && !autoAddr.isEmpty()) {
        if (m_phoneAddress != autoAddr) {
            m_phoneAddress = autoAddr;
            m_phoneName = autoName.isEmpty() ? autoAddr : autoName;
            phoneDirty = true;
            BluetoothDevices::connectMessageProfile(m_phoneAddress, nullptr);
        } else if (!autoName.isEmpty() && autoName != m_phoneName) {
            m_phoneName = autoName;
            phoneDirty = true;
        }
        if (phoneDirty)
            saveSettings();
    }

    QVariantList out;
    for (const QVariant &item : listed) {
        QVariantMap map = item.toMap();
        const QString addr = normalizeMac(map.value(QStringLiteral("address")).toString());
        map.insert(QStringLiteral("address"), addr);
        map.insert(QStringLiteral("active"), addr == m_activeAddress);
        map.insert(QStringLiteral("phone"), addr == m_phoneAddress);
        out.append(map);
        if (addr == m_activeAddress) {
            const QString name = map.value(QStringLiteral("name")).toString();
            if (!name.isEmpty() && name != m_activeName) {
                m_activeName = name;
                emit activeChanged();
            }
        }
        if (addr == m_phoneAddress) {
            const QString name = map.value(QStringLiteral("name")).toString();
            if (!name.isEmpty() && name != m_phoneName) {
                m_phoneName = name;
                phoneDirty = true;
            }
        }
    }
    m_devices = out;
    emit devicesChanged();
    emit activeChanged();
    emit phoneChanged();

    QStringList parts;
    if (!m_phoneAddress.isEmpty()) {
        parts << QStringLiteral("电话 %1%2")
                     .arg(m_phoneName.isEmpty() ? m_phoneAddress : m_phoneName,
                          phoneConnected() ? QString() : QStringLiteral("·未连"));
    }
    if (m_activeAddress.isEmpty()) {
        parts << QStringLiteral("媒体 本机");
    } else {
        parts << QStringLiteral("媒体 %1%2")
                     .arg(m_activeName.isEmpty() ? m_activeAddress : m_activeName,
                          activeConnected() ? QString() : QStringLiteral("·未连"));
    }
    setStatus(parts.join(QStringLiteral(" · ")));
}

void BluetoothMediaHub::refresh()
{
    applyDeviceList(BluetoothDevices::listDevices());
}

void BluetoothMediaHub::scheduleBootReconnect()
{
    QTimer::singleShot(3500, this, &BluetoothMediaHub::autoReconnect);
    QTimer::singleShot(9000, this, &BluetoothMediaHub::autoReconnect);
    QTimer::singleShot(16000, this, &BluetoothMediaHub::autoReconnect);
}

void BluetoothMediaHub::maybeRuntimeReconnect()
{
    if (!m_autoReconnectWanted || m_connecting || m_scanning || m_reconnectBusy)
        return;
    if (activeConnected() || phoneConnected()) {
        m_bootReconnectDone = true;
        return;
    }
    if (m_phoneAddress.isEmpty() && m_activeAddress.isEmpty())
        return;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (now - m_lastReconnectMs < 45000)
        return;
    autoReconnect();
}

void BluetoothMediaHub::autoReconnect()
{
    if (m_reconnectBusy || m_connecting)
        return;
#ifdef Q_OS_LINUX
    QProcess::execute(QStringLiteral("hciconfig"), {QStringLiteral("hci0"), QStringLiteral("up")});
    QProcess::execute(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("on")});
    QProcess::execute(QStringLiteral("bluetoothctl"), {QStringLiteral("pairable"), QStringLiteral("on")});
#endif
    refresh();
    if (activeConnected() || phoneConnected()) {
        m_bootReconnectDone = true;
        m_autoReconnectWanted = true;
        return;
    }
#ifdef Q_OS_LINUX
    {
        QProcess hc;
        hc.start(QStringLiteral("hcitool"), {QStringLiteral("con")});
        if (hc.waitForFinished(1200)) {
            const QString con = QString::fromUtf8(hc.readAllStandardOutput()).toUpper();
            const QString phone = normalizeMac(m_phoneAddress);
            const QString active = normalizeMac(m_activeAddress);
            if ((phone.size() == 17 && con.contains(phone))
                || (active.size() == 17 && con.contains(active))) {
                m_bootReconnectDone = true;
                m_autoReconnectWanted = true;
                return;
            }
        }
    }
#endif

    QStringList targets;
    auto push = [&](const QString &mac) {
        const QString a = normalizeMac(mac);
        if (a.size() != 17 || targets.contains(a))
            return;
        targets.append(a);
    };
    push(m_phoneAddress);
    push(m_activeAddress);
    for (const QVariant &item : m_devices) {
        const QVariantMap map = item.toMap();
        if (!map.value(QStringLiteral("paired")).toBool())
            continue;
        push(map.value(QStringLiteral("address")).toString());
    }
    if (targets.isEmpty())
        return;

    // 未配对禁止自动 authenticate/connect：否则会每 12s 打手机配对框，且 Trusted 无 LinkKey 时必失败。
    QStringList pairedTargets;
    for (const QString &mac : targets) {
        if (BluetoothDevices::isPaired(mac))
            pairedTargets.append(mac);
    }
    if (pairedTargets.isEmpty()) {
        m_autoReconnectWanted = false;
        setStatus(QStringLiteral("蓝牙未配对，请先手动配对"));
        return;
    }

    m_reconnectBusy = true;
    m_lastReconnectMs = QDateTime::currentMSecsSinceEpoch();
    setStatus(QStringLiteral("自动扫描重连…"));
    (void)QtConcurrent::run([this, pairedTargets]() {
        QString lastOk;
        for (const QString &mac : pairedTargets) {
            QString error;
            if (!BluetoothDevices::connectDevice(mac, &error))
                continue;
            lastOk = mac;
            BluetoothDevices::connectAudioProfile(mac, nullptr);
            BluetoothDevices::connectMessageProfile(mac, nullptr);
            break;
        }
        QMetaObject::invokeMethod(this, [this, lastOk]() {
            m_reconnectBusy = false;
            if (!lastOk.isEmpty()) {
                m_bootReconnectDone = true;
                m_autoReconnectWanted = true;
                const QString name = deviceName(lastOk);
                m_phoneAddress = lastOk;
                m_phoneName = name;
                if (m_activeAddress.isEmpty()) {
                    m_activeAddress = lastOk;
                    m_activeName = name;
                }
                saveSettings();
                emit activeChanged();
                emit phoneChanged();
                routePulseBluez(lastOk);
                setStatus(QStringLiteral("已自动连接 %1").arg(name));
            }
            refresh();
        }, Qt::QueuedConnection);
    });
}

void BluetoothMediaHub::startScan(int timeoutMs)
{
    if (m_scanning)
        return;
    m_scanning = true;
    emit scanningChanged();
    m_timer.stop();
    setStatus(QStringLiteral("正在扫描…"));
    const int ms = qBound(5000, timeoutMs, 30000);
    (void)QtConcurrent::run([this, ms]() {
        const QVariantList listed = BluetoothDevices::scanDevices(ms);
        QMetaObject::invokeMethod(this, [this, listed]() {
            applyDeviceList(listed);
            m_scanning = false;
            emit scanningChanged();
            setStatus(QStringLiteral("扫描完成 · %1 台设备").arg(m_devices.size()));
            if (!m_timer.isActive())
                m_timer.start();
        }, Qt::QueuedConnection);
    });
}

bool BluetoothMediaHub::selectDevice(const QString &address)
{
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        setStatus(QStringLiteral("地址无效"));
        return false;
    }

    const QString name = deviceName(mac);
    setStatus(QStringLiteral("切换媒体到 %1…").arg(name));

    for (const QVariant &item : m_devices) {
        const QVariantMap map = item.toMap();
        const QString other = normalizeMac(map.value(QStringLiteral("address")).toString());
        if (other.size() != 17 || other == mac)
            continue;
        BluetoothDevices::disconnectAudioProfile(other, nullptr);
    }

    QString error;
    if (!BluetoothDevices::isPaired(mac)) {
        if (!BluetoothDevices::authenticate(mac, &error)) {
            setStatus(error.isEmpty() ? QStringLiteral("配对失败") : error);
            return false;
        }
    }
    if (!BluetoothDevices::connectDevice(mac, &error)) {
        setStatus(error.isEmpty() ? QStringLiteral("连接失败") : error);
        refresh();
        return false;
    }
    BluetoothDevices::connectAudioProfile(mac, nullptr);

    routePulseBluez(mac);
    m_activeAddress = mac;
    m_activeName = name;
    m_autoReconnectWanted = true;
    saveSettings();
    emit activeChanged();
    refresh();
    return true;
}

void BluetoothMediaHub::clearActive()
{
    if (!m_activeAddress.isEmpty())
        BluetoothDevices::disconnectAudioProfile(m_activeAddress, nullptr);
    m_activeAddress.clear();
    m_activeName.clear();
    m_autoReconnectWanted = !m_phoneAddress.isEmpty();
    saveSettings();
    emit activeChanged();
    refresh();
}

bool BluetoothMediaHub::selectPhoneDevice(const QString &address)
{
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        setStatus(QStringLiteral("地址无效"));
        return false;
    }

    const QString name = deviceName(mac);
    setStatus(QStringLiteral("切换电话到 %1…").arg(name));

    QString error;
    if (!BluetoothDevices::isPaired(mac)) {
        if (!BluetoothDevices::authenticate(mac, &error)) {
            setStatus(error.isEmpty() ? QStringLiteral("配对失败") : error);
            return false;
        }
    }
    if (!BluetoothDevices::connectDevice(mac, &error)) {
        setStatus(error.isEmpty() ? QStringLiteral("连接失败") : error);
        refresh();
        return false;
    }
    BluetoothDevices::connectMessageProfile(mac, nullptr);

    m_phoneAddress = mac;
    m_phoneName = name;
    m_autoReconnectWanted = true;
    saveSettings();
    emit phoneChanged();
    refresh();
    return true;
}

void BluetoothMediaHub::clearPhone()
{
    m_phoneAddress.clear();
    m_phoneName.clear();
    m_autoReconnectWanted = !m_activeAddress.isEmpty();
    saveSettings();
    emit phoneChanged();
    refresh();
}

bool BluetoothMediaHub::pairDevice(const QString &address)
{
    QString error;
    if (!BluetoothDevices::authenticate(address, &error)) {
        setStatus(error.isEmpty() ? QStringLiteral("配对失败") : error);
        refresh();
        return false;
    }
    setStatus(QStringLiteral("配对成功"));
    refresh();
    return true;
}

bool BluetoothMediaHub::connectDevice(const QString &address)
{
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        setStatus(QStringLiteral("地址无效"));
        return false;
    }
    setStatus(QStringLiteral("连接 %1…").arg(deviceName(mac)));
    QString error;
    if (!BluetoothDevices::isPaired(mac)) {
        if (!BluetoothDevices::authenticate(mac, &error)) {
            setStatus(error.isEmpty() ? QStringLiteral("配对失败") : error);
            refresh();
            return false;
        }
    }
    if (!BluetoothDevices::connectDevice(mac, &error)) {
        setStatus(error.isEmpty() ? QStringLiteral("连接失败") : error);
        refresh();
        return false;
    }
    BluetoothDevices::connectMessageProfile(mac, nullptr);
    BluetoothDevices::connectAudioProfile(mac, nullptr);
    routePulseBluez(mac);
    m_phoneAddress = mac;
    m_phoneName = deviceName(mac);
    if (m_activeAddress.isEmpty()) {
        m_activeAddress = mac;
        m_activeName = m_phoneName;
        emit activeChanged();
    }
    m_autoReconnectWanted = true;
    saveSettings();
    emit phoneChanged();
    setStatus(QStringLiteral("已连接 %1").arg(m_phoneName));
    refresh();
    return true;
}

void BluetoothMediaHub::connectDeviceAsync(const QString &address)
{
    const QString mac = normalizeMac(address);
    if (mac.size() != 17 || m_connecting)
        return;
    m_connecting = true;
    emit connectingChanged();
    const QString name = deviceName(mac);
    setStatus(QStringLiteral("正在配对连接 %1…").arg(name));
    (void)QtConcurrent::run([this, mac, name]() {
        QString error;
        bool ok = true;
        if (!BluetoothDevices::isPaired(mac))
            ok = BluetoothDevices::authenticate(mac, &error);
        if (ok)
            ok = BluetoothDevices::connectDevice(mac, &error);
        if (ok) {
            BluetoothDevices::connectMessageProfile(mac, nullptr);
            BluetoothDevices::connectAudioProfile(mac, nullptr);
        }
        const QString msg = ok ? QStringLiteral("已连接 %1").arg(name)
                               : (error.isEmpty() ? QStringLiteral("连接失败") : error);
        QMetaObject::invokeMethod(this, [this, ok, mac, name, msg]() {
            m_connecting = false;
            emit connectingChanged();
            if (ok) {
                routePulseBluez(mac);
                m_phoneAddress = mac;
                m_phoneName = name;
                m_autoReconnectWanted = true;
                if (m_activeAddress.isEmpty()) {
                    m_activeAddress = mac;
                    m_activeName = name;
                    emit activeChanged();
                }
                saveSettings();
                emit phoneChanged();
            }
            setStatus(msg);
            refresh();
            emit connectFinished(ok, msg);
        }, Qt::QueuedConnection);
    });
}

bool BluetoothMediaHub::disconnectDevice(const QString &address)
{
    const QString mac = normalizeMac(address);
    QString error;
    if (!BluetoothDevices::disconnectDevice(mac, &error)) {
        setStatus(error.isEmpty() ? QStringLiteral("断开失败") : error);
        refresh();
        return false;
    }
    if (mac == m_phoneAddress || mac == m_activeAddress)
        m_autoReconnectWanted = false;
    setStatus(QStringLiteral("已断开"));
    refresh();
    return true;
}
