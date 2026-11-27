#include "UsbIapTransport.hpp"

#include <QDir>
#include <QFile>
#include <QFileInfo>

#ifdef Q_OS_LINUX
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <linux/usbdevice_fs.h>
#endif

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <setupapi.h>
#include <winusb.h>
#include <initguid.h>
#include <usbiodef.h>
#pragma comment(lib, "setupapi.lib")
#pragma comment(lib, "winusb.lib")
#endif

namespace {
constexpr quint16 kAppleVid = 0x05ac;
}

UsbIapTransport::UsbIapTransport(QObject *parent)
    : QObject(parent)
{
}

UsbIapTransport::~UsbIapTransport()
{
    close();
}

bool UsbIapTransport::applePhonePresent(QString *label)
{
    UsbIapTransport probe;
    const QList<UsbDev> list = probe.enumerateApple();
    if (list.isEmpty())
        return false;
    if (label)
        *label = list.first().name;
    return true;
}

bool UsbIapTransport::isOpen() const
{
#ifdef Q_OS_LINUX
    return m_fd >= 0;
#elif defined(Q_OS_WIN)
    return m_winUsb != nullptr;
#else
    return false;
#endif
}

void UsbIapTransport::close()
{
#ifdef Q_OS_LINUX
    if (m_fd >= 0) {
        if (m_iface >= 0)
            ::ioctl(m_fd, USBDEVFS_RELEASEINTERFACE, &m_iface);
        ::close(m_fd);
        m_fd = -1;
    }
#endif
#ifdef Q_OS_WIN
    if (m_winUsb) {
        WinUsb_Free(static_cast<WINUSB_INTERFACE_HANDLE>(m_winUsb));
        m_winUsb = nullptr;
    }
    if (m_winHandle) {
        CloseHandle(static_cast<HANDLE>(m_winHandle));
        m_winHandle = nullptr;
    }
#endif
    m_path.clear();
    m_label.clear();
    m_epIn = -1;
    m_epOut = -1;
    m_iface = 0;
}

QList<UsbIapTransport::UsbDev> UsbIapTransport::enumerateApple() const
{
    QList<UsbDev> out;
#ifdef Q_OS_LINUX
    const QDir sys(QStringLiteral("/sys/bus/usb/devices"));
    for (const QFileInfo &info : sys.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        const QString base = info.absoluteFilePath();
        if (!QFile::exists(base + QStringLiteral("/idVendor")))
            continue;
        QFile vidF(base + QStringLiteral("/idVendor"));
        QFile pidF(base + QStringLiteral("/idProduct"));
        QFile busF(base + QStringLiteral("/busnum"));
        QFile devF(base + QStringLiteral("/devnum"));
        if (!vidF.open(QIODevice::ReadOnly) || !pidF.open(QIODevice::ReadOnly)
            || !busF.open(QIODevice::ReadOnly) || !devF.open(QIODevice::ReadOnly))
            continue;
        bool okV = false;
        bool okP = false;
        const quint16 vid = quint16(QString::fromLatin1(vidF.readAll()).trimmed().toUInt(&okV, 16));
        const quint16 pid = quint16(QString::fromLatin1(pidF.readAll()).trimmed().toUInt(&okP, 16));
        if (!okV || !okP || vid != kAppleVid)
            continue;
        UsbDev dev;
        dev.vid = vid;
        dev.pid = pid;
        dev.sysPath = base;
        const int bus = QString::fromLatin1(busF.readAll()).trimmed().toInt();
        const int num = QString::fromLatin1(devF.readAll()).trimmed().toInt();
        dev.path = QStringLiteral("/dev/bus/usb/%1/%2")
                       .arg(bus, 3, 10, QLatin1Char('0'))
                       .arg(num, 3, 10, QLatin1Char('0'));
        QFile prod(base + QStringLiteral("/product"));
        if (prod.open(QIODevice::ReadOnly))
            dev.name = QString::fromUtf8(prod.readAll()).trimmed();
        if (dev.name.isEmpty())
            dev.name = QStringLiteral("Apple %1:%2")
                           .arg(vid, 4, 16, QLatin1Char('0'))
                           .arg(pid, 4, 16, QLatin1Char('0'));
        out.append(dev);
    }
#elif defined(Q_OS_WIN)
    HDEVINFO info = SetupDiGetClassDevsW(&GUID_DEVINTERFACE_USB_DEVICE, nullptr, nullptr,
                                         DIGCF_PRESENT | DIGCF_DEVICEINTERFACE);
    if (info == INVALID_HANDLE_VALUE)
        return out;
    SP_DEVICE_INTERFACE_DATA ifData{};
    ifData.cbSize = sizeof(ifData);
    for (DWORD i = 0; SetupDiEnumDeviceInterfaces(info, nullptr, &GUID_DEVINTERFACE_USB_DEVICE, i, &ifData); ++i) {
        DWORD need = 0;
        SetupDiGetDeviceInterfaceDetailW(info, &ifData, nullptr, 0, &need, nullptr);
        if (need == 0)
            continue;
        QByteArray buf(int(need), 0);
        auto *detail = reinterpret_cast<SP_DEVICE_INTERFACE_DETAIL_DATA_W *>(buf.data());
        detail->cbSize = sizeof(SP_DEVICE_INTERFACE_DETAIL_DATA_W);
        SP_DEVINFO_DATA devInfo{};
        devInfo.cbSize = sizeof(devInfo);
        if (!SetupDiGetDeviceInterfaceDetailW(info, &ifData, detail, need, nullptr, &devInfo))
            continue;
        UsbDev dev;
        dev.path = QString::fromWCharArray(detail->DevicePath);
        WCHAR idBuf[256]{};
        if (SetupDiGetDeviceInstanceIdW(info, &devInfo, idBuf, 256, nullptr)) {
            const QString id = QString::fromWCharArray(idBuf).toUpper();
            const int v = id.indexOf(QStringLiteral("VID_"));
            const int p = id.indexOf(QStringLiteral("PID_"));
            if (v >= 0)
                dev.vid = quint16(id.mid(v + 4, 4).toUInt(nullptr, 16));
            if (p >= 0)
                dev.pid = quint16(id.mid(p + 4, 4).toUInt(nullptr, 16));
        }
        if (dev.vid != kAppleVid)
            continue;
        dev.name = QStringLiteral("Apple %1:%2")
                       .arg(dev.vid, 4, 16, QLatin1Char('0'))
                       .arg(dev.pid, 4, 16, QLatin1Char('0'));
        out.append(dev);
    }
    SetupDiDestroyDeviceInfoList(info);
#endif
    return out;
}

bool UsbIapTransport::discoverBulk(const QString &sysPath, int *iface, int *epIn, int *epOut) const
{
    if (!iface || !epIn || !epOut)
        return false;
    *iface = -1;
    *epIn = -1;
    *epOut = -1;
#ifdef Q_OS_LINUX
    const QDir parent(QFileInfo(sysPath).absolutePath());
    const QString prefix = QFileInfo(sysPath).fileName() + QLatin1Char(':');
    for (const QFileInfo &ifaceDir : parent.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (!ifaceDir.fileName().startsWith(prefix))
            continue;
        const int colon = ifaceDir.fileName().lastIndexOf(QLatin1Char('.'));
        if (colon < 0)
            continue;
        bool ok = false;
        const int ifn = ifaceDir.fileName().mid(colon + 1).toInt(&ok);
        if (!ok)
            continue;
        int inEp = -1;
        int outEp = -1;
        const QDir epRoot(ifaceDir.absoluteFilePath());
        for (const QFileInfo &ep : epRoot.entryInfoList(QStringList{QStringLiteral("ep_*")},
                                                       QDir::Dirs | QDir::NoDotAndDotDot)) {
            QFile typeF(ep.absoluteFilePath() + QStringLiteral("/type"));
            QFile addrF(ep.absoluteFilePath() + QStringLiteral("/bEndpointAddress"));
            if (!typeF.open(QIODevice::ReadOnly) || !addrF.open(QIODevice::ReadOnly))
                continue;
            const QString type = QString::fromLatin1(typeF.readAll()).trimmed().toLower();
            if (!type.contains(QLatin1String("bulk")))
                continue;
            bool okA = false;
            const int addr = QString::fromLatin1(addrF.readAll()).trimmed().toInt(&okA, 16);
            if (!okA)
                continue;
            if (addr & 0x80)
                inEp = addr;
            else
                outEp = addr;
        }
        if (inEp > 0 && outEp > 0) {
            *iface = ifn;
            *epIn = inEp;
            *epOut = outEp;
            return true;
        }
    }
#else
    Q_UNUSED(sysPath);
#endif
    return false;
}

bool UsbIapTransport::claimInterface(const UsbDev &dev, int iface, int epIn, int epOut, QString *error)
{
#ifdef Q_OS_LINUX
    close();
    m_fd = ::open(dev.path.toLocal8Bit().constData(), O_RDWR | O_CLOEXEC);
    if (m_fd < 0) {
        if (error)
            *error = QStringLiteral("打开 %1 失败").arg(dev.path);
        return false;
    }
    m_iface = iface;
    m_epIn = epIn;
    m_epOut = epOut;
    usbdevfs_ioctl command{};
    command.ifno = iface;
    command.ioctl_code = USBDEVFS_DISCONNECT;
    command.data = nullptr;
    ::ioctl(m_fd, USBDEVFS_IOCTL, &command);
    if (::ioctl(m_fd, USBDEVFS_CLAIMINTERFACE, &m_iface) < 0) {
        if (error)
            *error = QStringLiteral("CLAIMINTERFACE %1 失败").arg(iface);
        close();
        return false;
    }
    m_path = dev.path;
    m_label = dev.name;
    return true;
#elif defined(Q_OS_WIN)
    Q_UNUSED(iface);
    close();
    HANDLE h = CreateFileW(reinterpret_cast<LPCWSTR>(dev.path.utf16()), GENERIC_WRITE | GENERIC_READ,
                           FILE_SHARE_WRITE | FILE_SHARE_READ, nullptr, OPEN_EXISTING,
                           FILE_FLAG_OVERLAPPED, nullptr);
    if (h == INVALID_HANDLE_VALUE) {
        if (error)
            *error = QStringLiteral("CreateFile 失败");
        return false;
    }
    WINUSB_INTERFACE_HANDLE winusb = nullptr;
    if (!WinUsb_Initialize(h, &winusb)) {
        CloseHandle(h);
        if (error)
            *error = QStringLiteral("WinUsb_Initialize 失败");
        return false;
    }
    int foundIn = epIn;
    int foundOut = epOut;
    USB_INTERFACE_DESCRIPTOR idesc{};
    if (WinUsb_QueryInterfaceSettings(winusb, 0, &idesc)) {
        for (UCHAR i = 0; i < idesc.bNumEndpoints; ++i) {
            WINUSB_PIPE_INFORMATION pipe{};
            if (!WinUsb_QueryPipe(winusb, 0, i, &pipe))
                continue;
            if (pipe.PipeType != UsbdPipeTypeBulk)
                continue;
            if (USB_ENDPOINT_DIRECTION_IN(pipe.PipeId))
                foundIn = pipe.PipeId;
            else
                foundOut = pipe.PipeId;
        }
    }
    if (foundIn < 0)
        foundIn = 0x81;
    if (foundOut < 0)
        foundOut = 0x01;
    m_winHandle = h;
    m_winUsb = winusb;
    m_epIn = foundIn;
    m_epOut = foundOut;
    m_path = dev.path;
    m_label = dev.name;
    return true;
#else
    Q_UNUSED(dev);
    Q_UNUSED(iface);
    Q_UNUSED(epIn);
    Q_UNUSED(epOut);
    if (error)
        *error = QStringLiteral("当前平台不支持 USB iAP");
    return false;
#endif
}

bool UsbIapTransport::open(QString *error)
{
    const QList<UsbDev> devices = enumerateApple();
    if (devices.isEmpty()) {
        if (error)
            *error = QStringLiteral("未检测到 Apple USB 设备");
        return false;
    }

    for (const UsbDev &dev : devices) {
        int iface = 0;
        int epIn = 0x81;
        int epOut = 0x02;
        if (!dev.sysPath.isEmpty())
            discoverBulk(dev.sysPath, &iface, &epIn, &epOut);
        if (iface < 0)
            iface = 0;
        if (epIn < 0)
            epIn = 0x81;
        if (epOut < 0)
            epOut = 0x02;
        if (claimInterface(dev, iface, epIn, epOut, error))
            return true;
    }
    if (error && error->isEmpty())
        *error = QStringLiteral("无法打开 Apple iAP 接口（请信任此电脑）");
    return false;
}

qint64 UsbIapTransport::writeBytes(const QByteArray &data)
{
    if (data.isEmpty() || !isOpen())
        return -1;
#ifdef Q_OS_LINUX
    usbdevfs_bulktransfer bulk{};
    bulk.ep = m_epOut;
    bulk.len = data.size();
    bulk.timeout = 1000;
    bulk.data = const_cast<char *>(data.constData());
    if (::ioctl(m_fd, USBDEVFS_BULK, &bulk) < 0)
        return -1;
    return qint64(bulk.len);
#elif defined(Q_OS_WIN)
    ULONG transferred = 0;
    if (!WinUsb_WritePipe(static_cast<WINUSB_INTERFACE_HANDLE>(m_winUsb), UCHAR(m_epOut),
                          reinterpret_cast<PUCHAR>(const_cast<char *>(data.constData())),
                          ULONG(data.size()), &transferred, nullptr))
        return -1;
    return qint64(transferred);
#else
    return -1;
#endif
}

QByteArray UsbIapTransport::readBytes(int maxBytes, int timeoutMs)
{
    if (maxBytes <= 0 || !isOpen())
        return {};
    QByteArray buf(maxBytes, Qt::Uninitialized);
#ifdef Q_OS_LINUX
    usbdevfs_bulktransfer bulk{};
    bulk.ep = m_epIn;
    bulk.len = maxBytes;
    bulk.timeout = timeoutMs;
    bulk.data = buf.data();
    if (::ioctl(m_fd, USBDEVFS_BULK, &bulk) < 0)
        return {};
    const int n = int(bulk.len);
    if (n <= 0 || n > maxBytes)
        return {};
    buf.resize(n);
    return buf;
#elif defined(Q_OS_WIN)
    Q_UNUSED(timeoutMs);
    ULONG transferred = 0;
    if (!WinUsb_ReadPipe(static_cast<WINUSB_INTERFACE_HANDLE>(m_winUsb), UCHAR(m_epIn),
                         reinterpret_cast<PUCHAR>(buf.data()), ULONG(maxBytes), &transferred, nullptr))
        return {};
    buf.resize(int(transferred));
    return buf;
#else
    Q_UNUSED(timeoutMs);
    return {};
#endif
}
