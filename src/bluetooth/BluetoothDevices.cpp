#include "BluetoothDevices.hpp"

#include <QElapsedTimer>
#include <QHash>
#include <QMutex>
#include <QMutexLocker>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QThread>
#include <QVariantMap>
#include <algorithm>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <bluetoothapis.h>
#pragma comment(lib, "Bthprops.lib")

namespace {

QString formatAddress(const BLUETOOTH_ADDRESS &addr)
{
    return QStringLiteral("%1:%2:%3:%4:%5:%6")
        .arg(addr.rgBytes[5], 2, 16, QLatin1Char('0'))
        .arg(addr.rgBytes[4], 2, 16, QLatin1Char('0'))
        .arg(addr.rgBytes[3], 2, 16, QLatin1Char('0'))
        .arg(addr.rgBytes[2], 2, 16, QLatin1Char('0'))
        .arg(addr.rgBytes[1], 2, 16, QLatin1Char('0'))
        .arg(addr.rgBytes[0], 2, 16, QLatin1Char('0'))
        .toUpper();
}

bool parseAddress(const QString &address, BLUETOOTH_ADDRESS *out)
{
    const QStringList parts = address.split(QLatin1Char(':'));
    if (parts.size() != 6 || !out)
        return false;
    BLUETOOTH_ADDRESS addr{};
    for (int i = 0; i < 6; ++i) {
        bool ok = false;
        const int v = parts[i].toInt(&ok, 16);
        if (!ok || v < 0 || v > 255)
            return false;
        addr.rgBytes[5 - i] = BYTE(v);
    }
    *out = addr;
    return true;
}

bool lookupDevice(const QString &address, BLUETOOTH_DEVICE_INFO *info)
{
    BLUETOOTH_ADDRESS addr{};
    if (!parseAddress(address, &addr) || !info)
        return false;

    BLUETOOTH_DEVICE_SEARCH_PARAMS params{};
    params.dwSize = sizeof(params);
    params.fReturnAuthenticated = TRUE;
    params.fReturnRemembered = TRUE;
    params.fReturnUnknown = TRUE;
    params.fReturnConnected = TRUE;
    params.fIssueInquiry = FALSE;
    params.cTimeoutMultiplier = 1;
    params.hRadio = nullptr;

    BLUETOOTH_DEVICE_INFO found{};
    found.dwSize = sizeof(found);
    HBLUETOOTH_DEVICE_FIND find = BluetoothFindFirstDevice(&params, &found);
    if (!find)
        return false;

    bool ok = false;
    do {
        if (memcmp(found.Address.rgBytes, addr.rgBytes, 6) == 0) {
            *info = found;
            ok = true;
            break;
        }
    } while (BluetoothFindNextDevice(find, &found));
    BluetoothFindDeviceClose(find);
    return ok;
}

} // namespace
#endif

#ifdef Q_OS_LINUX
namespace {

QString runBt(const QStringList &args, int timeoutMs = 8000)
{
    QProcess proc;
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.start(QStringLiteral("bluetoothctl"), args);
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        proc.waitForFinished(1000);
        return {};
    }
    return QString::fromUtf8(proc.readAll());
}

QString runBtSession(const QStringList &commands, int timeoutMs = 45000)
{
    QProcess proc;
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.start(QStringLiteral("bluetoothctl"), QStringList());
    if (!proc.waitForStarted(3000))
        return {};
    for (const QString &cmd : commands) {
        proc.write(cmd.toUtf8());
        proc.write("\n");
    }
    proc.write("quit\n");
    if (!proc.waitForFinished(timeoutMs)) {
        proc.kill();
        proc.waitForFinished(1000);
    }
    return QString::fromUtf8(proc.readAll());
}

QString normalizeMac(QString value)
{
    value = value.trimmed().toUpper().replace(QLatin1Char('-'), QLatin1Char(':'));
    return value;
}

QString stripAnsi(QString value)
{
    value.remove(QRegularExpression(QStringLiteral("\x1B\\[[0-9;]*[A-Za-z]")));
    value.remove(QChar(0x01));
    value.remove(QChar(0x02));
    return value;
}

bool isPlaceholderName(const QString &name, const QString &address)
{
    const QString n = normalizeMac(name);
    if (n.isEmpty())
        return true;
    if (n == address)
        return true;
    static const QRegularExpression macRe(
        QStringLiteral("^[0-9A-F]{2}([:\\-])(?:[0-9A-F]{2}\\1){4}[0-9A-F]{2}$"));
    return macRe.match(name.trimmed().toUpper()).hasMatch();
}

QString parseInfoField(const QString &info, const QString &key)
{
    const QRegularExpression re(QStringLiteral("(^|\\n)\\s*%1:\\s*(.+)").arg(key));
    const auto m = re.match(info);
    return m.hasMatch() ? m.captured(2).trimmed() : QString();
}

QHash<QString, QString> resolveNames(const QStringList &addresses)
{
    QHash<QString, QString> out;
    if (addresses.isEmpty())
        return out;
    QStringList cmds;
    cmds.reserve(addresses.size());
    for (const QString &addr : addresses)
        cmds << (QStringLiteral("info ") + addr);
    const QString blob = stripAnsi(runBtSession(cmds, qMin(60000, 1500 * addresses.size() + 5000)));
    const QStringList blocks = blob.split(QStringLiteral("Device "), Qt::SkipEmptyParts);
    for (const QString &block : blocks) {
        const QRegularExpression addrRe(QStringLiteral("^([0-9A-Fa-f:]{17})"));
        const auto am = addrRe.match(block);
        if (!am.hasMatch())
            continue;
        const QString addr = normalizeMac(am.captured(1));
        QString name = parseInfoField(block, QStringLiteral("Alias"));
        if (isPlaceholderName(name, addr))
            name = parseInfoField(block, QStringLiteral("Name"));
        if (!isPlaceholderName(name, addr))
            out.insert(addr, name);
    }
    return out;
}

void unblockRadio()
{
    QProcess::execute(QStringLiteral("hciconfig"), {QStringLiteral("hci0"), QStringLiteral("up")});
}

} // namespace
#endif

namespace BluetoothDevices {

bool ensurePowered()
{
#ifdef Q_OS_WIN
    return !localAdapterAddress().isEmpty();
#elif defined(Q_OS_LINUX)
    unblockRadio();
    runBt({QStringLiteral("power"), QStringLiteral("on")});
    runBt({QStringLiteral("pairable"), QStringLiteral("on")});
    runBt({QStringLiteral("discoverable"), QStringLiteral("on")});
    const QString out = runBt({QStringLiteral("show")});
    return out.contains(QStringLiteral("Powered: yes"));
#else
    return false;
#endif
}

QString localAdapterAddress()
{
#ifdef Q_OS_WIN
    BLUETOOTH_FIND_RADIO_PARAMS params{};
    params.dwSize = sizeof(params);
    HANDLE radio = nullptr;
    const HBLUETOOTH_RADIO_FIND find = BluetoothFindFirstRadio(&params, &radio);
    if (!find)
        return {};
    QString address;
    do {
        BLUETOOTH_RADIO_INFO info{};
        info.dwSize = sizeof(info);
        if (BluetoothGetRadioInfo(radio, &info) == ERROR_SUCCESS) {
            address = formatAddress(info.address);
            ::CloseHandle(radio);
            break;
        }
        ::CloseHandle(radio);
        radio = nullptr;
    } while (BluetoothFindNextRadio(find, &radio));
    BluetoothFindRadioClose(find);
    return address;
#elif defined(Q_OS_LINUX)
    const QString out = runBt({QStringLiteral("show")});
    const QRegularExpression re(QStringLiteral("Controller\\s+([0-9A-Fa-f:]{17})"));
    const auto m = re.match(out);
    return m.hasMatch() ? normalizeMac(m.captured(1)) : QString();
#else
    return {};
#endif
}

QVariantList listDevices()
{
    static QMutex mu;
    static QVariantList cached;
    static QElapsedTimer age;
    static bool have = false;
    {
        QMutexLocker lock(&mu);
        if (have && age.isValid() && age.elapsed() < 2500)
            return cached;
    }

    QVariantList out;
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_SEARCH_PARAMS params{};
    params.dwSize = sizeof(params);
    params.fReturnAuthenticated = TRUE;
    params.fReturnRemembered = TRUE;
    params.fReturnUnknown = TRUE;
    params.fReturnConnected = TRUE;
    params.fIssueInquiry = FALSE;
    params.cTimeoutMultiplier = 1;
    params.hRadio = nullptr;

    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);

    HBLUETOOTH_DEVICE_FIND find = BluetoothFindFirstDevice(&params, &info);
    if (!find)
        return out;

    QSet<QString> seen;
    do {
        const QString address = formatAddress(info.Address);
        if (seen.contains(address))
            continue;
        seen.insert(address);

        QVariantMap item;
        item.insert(QStringLiteral("name"),
                    QString::fromWCharArray(info.szName).trimmed());
        item.insert(QStringLiteral("address"), address);
        item.insert(QStringLiteral("paired"), info.fAuthenticated != FALSE);
        item.insert(QStringLiteral("connected"), info.fConnected != FALSE);
        out.append(item);
    } while (BluetoothFindNextDevice(find, &info));

    BluetoothFindDeviceClose(find);

    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const auto ma = a.toMap();
        const auto mb = b.toMap();
        if (ma.value(QStringLiteral("paired")).toBool() != mb.value(QStringLiteral("paired")).toBool())
            return ma.value(QStringLiteral("paired")).toBool();
        if (ma.value(QStringLiteral("connected")).toBool() != mb.value(QStringLiteral("connected")).toBool())
            return ma.value(QStringLiteral("connected")).toBool();
        return ma.value(QStringLiteral("name")).toString() < mb.value(QStringLiteral("name")).toString();
    });
#elif defined(Q_OS_LINUX)
    ensurePowered();

    QSet<QString> paired;
    for (QString line : runBt({QStringLiteral("paired-devices")}).split(QLatin1Char('\n'))) {
        line = stripAnsi(line);
        const QRegularExpression re(QStringLiteral("Device\\s+([0-9A-Fa-f:]{17})"));
        const auto m = re.match(line);
        if (m.hasMatch())
            paired.insert(normalizeMac(m.captured(1)));
    }
    if (paired.isEmpty()) {
        for (QString line : runBt({QStringLiteral("devices"), QStringLiteral("Paired")})
                                 .split(QLatin1Char('\n'))) {
            line = stripAnsi(line);
            if (line.contains(QStringLiteral("Too many arguments")))
                break;
            const QRegularExpression re(QStringLiteral("Device\\s+([0-9A-Fa-f:]{17})"));
            const auto m = re.match(line);
            if (m.hasMatch())
                paired.insert(normalizeMac(m.captured(1)));
        }
    }

    QSet<QString> connected;
    {
        QProcess hc;
        hc.setProcessChannelMode(QProcess::MergedChannels);
        hc.start(QStringLiteral("hcitool"), {QStringLiteral("con")});
        if (hc.waitForFinished(1500)) {
            const QRegularExpression re(QStringLiteral("([0-9A-Fa-f:]{17})"));
            for (QString line : QString::fromUtf8(hc.readAll()).split(QLatin1Char('\n'))) {
                if (!line.contains(QStringLiteral("ACL")) && !line.contains(QStringLiteral("SCO")))
                    continue;
                const auto m = re.match(line);
                if (m.hasMatch())
                    connected.insert(normalizeMac(m.captured(1)));
            }
        }
        if (connected.isEmpty()) {
            for (QString line : runBt({QStringLiteral("devices"), QStringLiteral("Connected")})
                                     .split(QLatin1Char('\n'))) {
                line = stripAnsi(line);
                if (line.contains(QStringLiteral("Too many arguments")))
                    break;
                const QRegularExpression re(QStringLiteral("Device\\s+([0-9A-Fa-f:]{17})"));
                const auto m = re.match(line);
                if (m.hasMatch())
                    connected.insert(normalizeMac(m.captured(1)));
            }
        }
    }

    QSet<QString> seen;
    QStringList needResolve;
    for (QString line : runBt({QStringLiteral("devices")}).split(QLatin1Char('\n'))) {
        line = stripAnsi(line);
        const QRegularExpression re(QStringLiteral("Device\\s+([0-9A-Fa-f:]{17})\\s*(.*)"));
        const auto m = re.match(line);
        if (!m.hasMatch())
            continue;
        const QString address = normalizeMac(m.captured(1));
        if (seen.contains(address))
            continue;
        seen.insert(address);
        QString name = m.captured(2).trimmed();
        if (isPlaceholderName(name, address)) {
            name.clear();
            needResolve << address;
        }
        QVariantMap item;
        item.insert(QStringLiteral("name"), name);
        item.insert(QStringLiteral("address"), address);
        item.insert(QStringLiteral("paired"), paired.contains(address));
        item.insert(QStringLiteral("connected"), connected.contains(address));
        out.append(item);
    }

    // Prefer resolving paired/connected first (real phones), then a few unknowns.
    std::sort(needResolve.begin(), needResolve.end(), [&](const QString &a, const QString &b) {
        const int sa = (paired.contains(a) ? 2 : 0) + (connected.contains(a) ? 1 : 0);
        const int sb = (paired.contains(b) ? 2 : 0) + (connected.contains(b) ? 1 : 0);
        return sa > sb;
    });
    if (needResolve.size() > 24)
        needResolve = needResolve.mid(0, 24);
    const QHash<QString, QString> names = resolveNames(needResolve);
    for (QVariant &entry : out) {
        QVariantMap map = entry.toMap();
        const QString addr = map.value(QStringLiteral("address")).toString();
        QString name = map.value(QStringLiteral("name")).toString();
        if (isPlaceholderName(name, addr) && names.contains(addr))
            name = names.value(addr);
        if (isPlaceholderName(name, addr))
            name = QStringLiteral("未知设备");
        map.insert(QStringLiteral("name"), name);
        entry = map;
    }

    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        const auto ma = a.toMap();
        const auto mb = b.toMap();
        if (ma.value(QStringLiteral("paired")).toBool() != mb.value(QStringLiteral("paired")).toBool())
            return ma.value(QStringLiteral("paired")).toBool();
        if (ma.value(QStringLiteral("connected")).toBool() != mb.value(QStringLiteral("connected")).toBool())
            return ma.value(QStringLiteral("connected")).toBool();
        return ma.value(QStringLiteral("name")).toString() < mb.value(QStringLiteral("name")).toString();
    });
#endif
    {
        QMutexLocker lock(&mu);
        cached = out;
        have = true;
        age.restart();
    }
    return out;
}

QVariantList scanDevices(int timeoutMs)
{
#ifdef Q_OS_WIN
    QVariantList out;
    BLUETOOTH_DEVICE_SEARCH_PARAMS params{};
    params.dwSize = sizeof(params);
    params.fReturnAuthenticated = TRUE;
    params.fReturnRemembered = TRUE;
    params.fReturnUnknown = TRUE;
    params.fReturnConnected = TRUE;
    params.fIssueInquiry = TRUE;
    params.cTimeoutMultiplier = static_cast<UCHAR>(qBound(2, (timeoutMs + 1279) / 1280, 48));
    params.hRadio = nullptr;

    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    HBLUETOOTH_DEVICE_FIND find = BluetoothFindFirstDevice(&params, &info);
    if (!find)
        return listDevices();

    QSet<QString> seen;
    do {
        const QString address = formatAddress(info.Address);
        if (seen.contains(address))
            continue;
        seen.insert(address);
        QVariantMap item;
        item.insert(QStringLiteral("name"), QString::fromWCharArray(info.szName).trimmed());
        item.insert(QStringLiteral("address"), address);
        item.insert(QStringLiteral("paired"), info.fAuthenticated != FALSE);
        item.insert(QStringLiteral("connected"), info.fConnected != FALSE);
        out.append(item);
    } while (BluetoothFindNextDevice(find, &info));
    BluetoothFindDeviceClose(find);
    return out.isEmpty() ? listDevices() : out;
#elif defined(Q_OS_LINUX)
    ensurePowered();
    const int sec = qBound(5, (timeoutMs + 999) / 1000, 30);
    QProcess proc;
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.start(QStringLiteral("bluetoothctl"),
               {QStringLiteral("--timeout"), QString::number(sec), QStringLiteral("scan"),
                QStringLiteral("on")});
    if (!proc.waitForFinished(timeoutMs + 5000)) {
        proc.kill();
        proc.waitForFinished(1000);
        runBtSession({QStringLiteral("scan off")}, 5000);
    }
    // Give BlueZ a moment to finish remote name requests.
    QThread::msleep(1200);
    return listDevices();
#else
    Q_UNUSED(timeoutMs);
    return {};
#endif
}

bool isPaired(const QString &address)
{
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    if (!lookupDevice(address, &info))
        return false;
    return info.fAuthenticated != FALSE;
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17)
        return false;
    const QString info = runBt({QStringLiteral("info"), mac});
    return info.contains(QStringLiteral("Paired: yes"));
#else
    Q_UNUSED(address);
    return false;
#endif
}

bool authenticate(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    if (!lookupDevice(address, &info)) {
        BLUETOOTH_ADDRESS addr{};
        if (!parseAddress(address, &addr)) {
            if (error)
                *error = QStringLiteral("蓝牙地址无效");
            return false;
        }
        info.Address = addr;
    }

    if (info.fAuthenticated) {
        if (error)
            *error = QStringLiteral("已配对");
        return true;
    }

    const DWORD rc = BluetoothAuthenticateDevice(nullptr, nullptr, &info, nullptr, TRUE);
    if (rc == ERROR_CANCELLED) {
        if (error)
            *error = QStringLiteral("已取消，请在电脑和手机上都点配对");
        return false;
    }
    if (rc != ERROR_SUCCESS) {
        if (error)
            *error = QStringLiteral("配对失败 (%1)，请确认手机上的配对码").arg(rc);
        return false;
    }

    for (int i = 0; i < 20; ++i) {
        Sleep(200);
        if (isPaired(address))
            return true;
    }

    if (error)
        *error = QStringLiteral("手机未确认配对码，配对未完成");
    return false;
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    if (isPaired(mac))
        return true;
    ensurePowered();
    // 不在此抢 default-agent；由 ivi-shell BluetoothPairAgent 弹窗确认 DisplayYesNo。
    const QString out = runBtSession(
        {QStringLiteral("pairable on"), QStringLiteral("pair ") + mac, QStringLiteral("trust ") + mac},
        90000);
    for (int i = 0; i < 30; ++i) {
        if (isPaired(mac))
            return true;
        QThread::msleep(200);
    }
    if (error)
        *error = out.trimmed().isEmpty() ? QStringLiteral("配对失败，请在手机上确认")
                                         : out.trimmed();
    return false;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持蓝牙配对");
    return false;
#endif
}

bool connectDevice(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    if (!lookupDevice(address, &info)) {
        if (error)
            *error = QStringLiteral("未找到设备");
        return false;
    }
    if (!info.fAuthenticated) {
        if (!authenticate(address, error))
            return false;
        if (!lookupDevice(address, &info)) {
            if (error)
                *error = QStringLiteral("配对后未找到设备");
            return false;
        }
    }
    // A2DP Sink UUID on host side: phone streams audio to us.
    GUID a2dp = {0x0000110b, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    GUID avrcp = {0x0000110e, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    BluetoothSetServiceState(nullptr, &info, &a2dp, BLUETOOTH_SERVICE_ENABLE);
    BluetoothSetServiceState(nullptr, &info, &avrcp, BLUETOOTH_SERVICE_ENABLE);
    return true;
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    ensurePowered();
    auto aclUp = [&]() -> bool {
        const QString info = runBt({QStringLiteral("info"), mac});
        if (info.contains(QStringLiteral("Connected: yes")))
            return true;
        QProcess hc;
        hc.start(QStringLiteral("hcitool"), {QStringLiteral("con")});
        if (!hc.waitForFinished(1200))
            return false;
        return QString::fromUtf8(hc.readAllStandardOutput()).toUpper().contains(mac);
    };
    if (aclUp())
        return true;
    const QString out = runBt({QStringLiteral("connect"), mac}, 30000);
    for (int i = 0; i < 20; ++i) {
        if (aclUp())
            return true;
        QThread::msleep(250);
    }
    if (error)
        *error = out.trimmed().isEmpty() ? QStringLiteral("连接失败") : out.trimmed();
    return false;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持");
    return false;
#endif
}

bool disconnectDevice(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    if (!lookupDevice(address, &info)) {
        if (error)
            *error = QStringLiteral("未找到设备");
        return false;
    }
    GUID a2dp = {0x0000110b, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    GUID avrcp = {0x0000110e, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    BluetoothSetServiceState(nullptr, &info, &a2dp, BLUETOOTH_SERVICE_DISABLE);
    BluetoothSetServiceState(nullptr, &info, &avrcp, BLUETOOTH_SERVICE_DISABLE);
    return true;
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    runBt({QStringLiteral("disconnect"), mac}, 15000);
    return true;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持");
    return false;
#endif
}

bool setAudioEnabled(const QString &address, bool enabled, QString *error)
{
    return enabled ? connectAudioProfile(address, error) : disconnectAudioProfile(address, error);
}

bool connectAudioProfile(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    return connectDevice(address, error);
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    runBt({QStringLiteral("power"), QStringLiteral("on")});
    const QString info = runBt({QStringLiteral("info"), mac});
    const bool linked = info.contains(QStringLiteral("Connected: yes"));
    if (!linked)
        runBt({QStringLiteral("connect"), mac}, 20000);
    if (!info.contains(QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb"))
        || !info.contains(QStringLiteral("Connected: yes"))) {
        QProcess proc;
        proc.setProcessChannelMode(QProcess::MergedChannels);
        proc.start(QStringLiteral("bluetoothctl"),
                   {QStringLiteral("connect-profile"), mac,
                    QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb")});
        if (!proc.waitForFinished(20000))
            proc.kill();
    }
    Q_UNUSED(error);
    return true;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持");
    return false;
#endif
}

bool disconnectAudioProfile(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    return disconnectDevice(address, error);
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    QProcess proc;
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.start(QStringLiteral("bluetoothctl"),
               {QStringLiteral("disconnect-profile"), mac,
                QStringLiteral("0000110b-0000-1000-8000-00805f9b34fb")});
    if (!proc.waitForFinished(15000))
        proc.kill();
    Q_UNUSED(error);
    return true;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持");
    return false;
#endif
}

bool connectMessageProfile(const QString &address, QString *error)
{
#ifdef Q_OS_WIN
    BLUETOOTH_DEVICE_INFO info{};
    info.dwSize = sizeof(info);
    if (!lookupDevice(address, &info)) {
        if (error)
            *error = QStringLiteral("未找到设备");
        return false;
    }
    if (!info.fAuthenticated) {
        if (!authenticate(address, error))
            return false;
        if (!lookupDevice(address, &info)) {
            if (error)
                *error = QStringLiteral("配对后未找到设备");
            return false;
        }
    }
    GUID map = {0x00001132, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    GUID hfp = {0x0000111f, 0x0000, 0x1000, {0x80, 0x00, 0x00, 0x80, 0x5f, 0x9b, 0x34, 0xfb}};
    BluetoothSetServiceState(nullptr, &info, &map, BLUETOOTH_SERVICE_ENABLE);
    BluetoothSetServiceState(nullptr, &info, &hfp, BLUETOOTH_SERVICE_ENABLE);
    return true;
#elif defined(Q_OS_LINUX)
    const QString mac = normalizeMac(address);
    if (mac.size() != 17) {
        if (error)
            *error = QStringLiteral("蓝牙地址无效");
        return false;
    }
    runBt({QStringLiteral("power"), QStringLiteral("on")});
    runBt({QStringLiteral("connect"), mac}, 20000);
    QProcess proc;
    proc.setProcessChannelMode(QProcess::MergedChannels);
    proc.start(QStringLiteral("bluetoothctl"),
               {QStringLiteral("connect-profile"), mac,
                QStringLiteral("00001132-0000-1000-8000-00805f9b34fb")});
    if (!proc.waitForFinished(20000))
        proc.kill();
    Q_UNUSED(error);
    return true;
#else
    Q_UNUSED(address);
    if (error)
        *error = QStringLiteral("当前平台不支持");
    return false;
#endif
}

} // namespace BluetoothDevices
