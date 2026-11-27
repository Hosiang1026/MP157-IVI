#include "LinuxEvdevKeys.hpp"

#include <Qt>

#if defined(Q_OS_LINUX)
#include <fcntl.h>
#include <linux/input.h>
#include <unistd.h>
#endif

LinuxEvdevKeys::LinuxEvdevKeys(QObject *parent)
    : QObject(parent)
{
}

LinuxEvdevKeys::~LinuxEvdevKeys()
{
    stop();
}

int LinuxEvdevKeys::mapCode(int code) const
{
    switch (code) {
    case 28: // KEY_ENTER (usr_button1)
        return Qt::Key_Home;
    case 30: // KEY_A (usr_button0)
        return Qt::Key_MediaTogglePlayPause;
    case 103:
        return Qt::Key_Up;
    case 108:
        return Qt::Key_Down;
    case 105:
        return Qt::Key_Left;
    case 106:
        return Qt::Key_Right;
    case 114:
        return Qt::Key_VolumeDown;
    case 115:
        return Qt::Key_VolumeUp;
    case 113:
        return Qt::Key_VolumeMute;
    default:
        return 0;
    }
}

bool LinuxEvdevKeys::start(const QString &device)
{
    stop();
    if (device.isEmpty())
        return false;
#if defined(Q_OS_LINUX)
    const int fd = ::open(device.toUtf8().constData(), O_RDONLY | O_NONBLOCK);
    if (fd < 0)
        return false;
    m_fd = fd;
    m_notifier = new QSocketNotifier(m_fd, QSocketNotifier::Read, this);
    connect(m_notifier, &QSocketNotifier::activated, this, [this](QSocketDescriptor) { onReady(); });
    return true;
#else
    return false;
#endif
}

void LinuxEvdevKeys::stop()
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
}

void LinuxEvdevKeys::onReady()
{
#if defined(Q_OS_LINUX)
    if (m_fd < 0)
        return;
    for (;;) {
        input_event ev {};
        const ssize_t n = ::read(m_fd, &ev, sizeof(ev));
        if (n < 0)
            break;
        if (n < ssize_t(sizeof(ev)))
            break;
        if (ev.type != EV_KEY)
            continue;
        if (ev.value != 0 && ev.value != 1)
            continue;
        const int qtKey = mapCode(int(ev.code));
        if (qtKey != 0)
            emit keyEvent(qtKey, ev.value == 1);
    }
#endif
}
