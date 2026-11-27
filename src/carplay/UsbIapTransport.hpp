#pragma once

#include <QByteArray>
#include <QObject>
#include <QString>

class UsbIapTransport : public QObject {
    Q_OBJECT
public:
    explicit UsbIapTransport(QObject *parent = nullptr);
    ~UsbIapTransport() override;

    static bool applePhonePresent(QString *label = nullptr);

    bool open(QString *error = nullptr);
    void close();
    bool isOpen() const;

    qint64 writeBytes(const QByteArray &data);
    QByteArray readBytes(int maxBytes, int timeoutMs = 200);

    QString deviceLabel() const { return m_label; }
    QString devicePath() const { return m_path; }

private:
    struct UsbDev {
        QString path;
        QString sysPath;
        quint16 vid = 0;
        quint16 pid = 0;
        QString name;
    };

    QList<UsbDev> enumerateApple() const;
    bool claimInterface(const UsbDev &dev, int iface, int epIn, int epOut, QString *error);
    bool discoverBulk(const QString &sysPath, int *iface, int *epIn, int *epOut) const;

    QString m_path;
    QString m_label;
    int m_epIn = -1;
    int m_epOut = -1;
    int m_iface = 0;
#ifdef Q_OS_LINUX
    int m_fd = -1;
#endif
#ifdef Q_OS_WIN
    void *m_winHandle = nullptr;
    void *m_winUsb = nullptr;
#endif
};
