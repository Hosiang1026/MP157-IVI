#include "SocketCanBus.hpp"

#include <QProcess>

#if defined(Q_OS_LINUX)
#include <cstdio>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <linux/can.h>
#include <linux/can/raw.h>
#include <net/if.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>
#endif

SocketCanBus::SocketCanBus(QObject *parent)
    : QObject(parent)
{
}

SocketCanBus::~SocketCanBus()
{
    stop();
}

bool SocketCanBus::isOpen() const
{
    return m_fd >= 0;
}

QString SocketCanBus::iface() const
{
    return m_iface;
}

bool SocketCanBus::bringUp(const QString &iface, int bitrate)
{
#if defined(Q_OS_LINUX)
    QProcess down;
    down.start(QStringLiteral("ip"),
               {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("down")});
    down.waitForFinished(1500);
    QProcess up;
    up.start(QStringLiteral("ip"),
             {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("type"),
              QStringLiteral("can"), QStringLiteral("bitrate"), QString::number(bitrate)});
    if (!up.waitForFinished(2000) || up.exitCode() != 0) {
        QProcess upOnly;
        upOnly.start(QStringLiteral("ip"),
                     {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
        upOnly.waitForFinished(1500);
        return upOnly.exitCode() == 0;
    }
    QProcess bring;
    bring.start(QStringLiteral("ip"),
                {QStringLiteral("link"), QStringLiteral("set"), iface, QStringLiteral("up")});
    bring.waitForFinished(1500);
    return bring.exitCode() == 0;
#else
    Q_UNUSED(iface);
    Q_UNUSED(bitrate);
    return false;
#endif
}

bool SocketCanBus::start(const QString &iface, int bitrate)
{
    stop();
    if (iface.isEmpty())
        return false;
#if defined(Q_OS_LINUX)
    bringUp(iface, bitrate > 0 ? bitrate : 500000);

    const int fd = ::socket(PF_CAN, SOCK_RAW, CAN_RAW);
    if (fd < 0)
        return false;

    ifreq ifr {};
    const QByteArray name = iface.toUtf8();
    std::snprintf(ifr.ifr_name, IFNAMSIZ, "%s", name.constData());
    if (::ioctl(fd, SIOCGIFINDEX, &ifr) < 0) {
        ::close(fd);
        return false;
    }

    sockaddr_can addr {};
    addr.can_family = AF_CAN;
    addr.can_ifindex = ifr.ifr_ifindex;
    if (::bind(fd, reinterpret_cast<sockaddr *>(&addr), sizeof(addr)) < 0) {
        ::close(fd);
        return false;
    }

    const int flags = ::fcntl(fd, F_GETFL, 0);
    if (flags >= 0)
        ::fcntl(fd, F_SETFL, flags | O_NONBLOCK);

    m_fd = fd;
    m_iface = iface;
    m_notifier = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_notifier, &QSocketNotifier::activated, this, [this](QSocketDescriptor) { onReady(); });
    emit linkChanged(true);
    return true;
#else
    Q_UNUSED(bitrate);
    return false;
#endif
}

void SocketCanBus::stop()
{
#if defined(Q_OS_LINUX)
    if (m_notifier) {
        m_notifier->setEnabled(false);
        m_notifier->deleteLater();
        m_notifier = nullptr;
    }
    if (m_fd >= 0) {
        ::close(m_fd);
        m_fd = -1;
    }
#endif
    if (!m_iface.isEmpty()) {
        m_iface.clear();
        emit linkChanged(false);
    }
}

void SocketCanBus::onReady()
{
#if defined(Q_OS_LINUX)
    if (m_fd < 0)
        return;
    for (;;) {
        can_frame frame {};
        const ssize_t n = ::read(m_fd, &frame, sizeof(frame));
        if (n < 0) {
            if (errno == EAGAIN || errno == EWOULDBLOCK)
                break;
            stop();
            break;
        }
        if (n < ssize_t(sizeof(frame)))
            break;
        const bool ext = (frame.can_id & CAN_EFF_FLAG) != 0;
        const quint32 id = frame.can_id & (ext ? CAN_EFF_MASK : CAN_SFF_MASK);
        const int len = qMin<int>(frame.can_dlc, CAN_MAX_DLEN);
        emit frameReceived(id, QByteArray(reinterpret_cast<const char *>(frame.data), len), ext);
    }
#endif
}
