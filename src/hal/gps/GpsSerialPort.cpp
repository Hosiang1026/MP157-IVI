#include "GpsSerialPort.hpp"

#include <QProcess>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#endif

void GpsSerialPort::configureBaud(const QString &device, int baudRate)
{
#ifdef Q_OS_LINUX
    if (device.isEmpty())
        return;
    QProcess::execute(QStringLiteral("stty"),
                      {QStringLiteral("-F"), device, QString::number(baudRate), QStringLiteral("cs8"),
                       QStringLiteral("-cstopb"), QStringLiteral("-parenb"), QStringLiteral("raw"),
                       QStringLiteral("-echo")});
#elif defined(Q_OS_WIN)
    QString path = device;
    if (!path.startsWith(QStringLiteral("\\\\.\\")))
        path = QStringLiteral("\\\\.\\") + path;
    HANDLE h = CreateFileW(reinterpret_cast<LPCWSTR>(path.utf16()), GENERIC_READ, 0, nullptr, OPEN_EXISTING, 0,
                           nullptr);
    if (h == INVALID_HANDLE_VALUE)
        return;
    DCB dcb{};
    dcb.DCBlength = sizeof(dcb);
    if (GetCommState(h, &dcb)) {
        dcb.BaudRate = DWORD(baudRate);
        dcb.ByteSize = 8;
        dcb.Parity = NOPARITY;
        dcb.StopBits = ONESTOPBIT;
        SetCommState(h, &dcb);
    }
    CloseHandle(h);
#else
    Q_UNUSED(device);
    Q_UNUSED(baudRate);
#endif
}

bool GpsSerialPort::open(const QString &device, int baudRate)
{
    close();
    if (device.isEmpty())
        return false;
    configureBaud(device, baudRate);
#ifdef Q_OS_WIN
    QString path = device;
    if (!path.startsWith(QStringLiteral("\\\\.\\")))
        path = QStringLiteral("\\\\.\\") + path;
    m_port.setFileName(path);
#else
    m_port.setFileName(device);
#endif
    return m_port.open(QIODevice::ReadOnly | QIODevice::Unbuffered);
}

void GpsSerialPort::close()
{
    if (m_port.isOpen())
        m_port.close();
}

bool GpsSerialPort::isOpen() const
{
    return m_port.isOpen();
}

QByteArray GpsSerialPort::read(qint64 maxBytes)
{
    if (!m_port.isOpen())
        return {};
    return m_port.read(maxBytes);
}

QString GpsSerialPort::errorString() const
{
    return m_port.errorString();
}
