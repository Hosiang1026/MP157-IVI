#pragma once

#include <QByteArray>
#include <QObject>
#include <QSocketNotifier>
#include <QString>

class SocketCanBus : public QObject {
    Q_OBJECT
public:
    explicit SocketCanBus(QObject *parent = nullptr);
    ~SocketCanBus() override;

    bool start(const QString &iface, int bitrate);
    void stop();
    bool isOpen() const;
    QString iface() const;

signals:
    void frameReceived(quint32 id, QByteArray data, bool extended);
    void linkChanged(bool up);

private:
    void onReady();
    bool bringUp(const QString &iface, int bitrate);

    QString m_iface;
    int m_fd = -1;
    QSocketNotifier *m_notifier = nullptr;
};
