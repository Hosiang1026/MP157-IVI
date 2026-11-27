#pragma once

#include <QByteArray>
#include <QFile>
#include <QString>

class GpsSerialPort {
public:
    bool open(const QString &device, int baudRate);
    void close();
    bool isOpen() const;
    QByteArray read(qint64 maxBytes = 1024);
    QString errorString() const;

    static void configureBaud(const QString &device, int baudRate);

private:
    QFile m_port;
};
