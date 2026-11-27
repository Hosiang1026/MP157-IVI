#pragma once

#include <QObject>
#include <QSocketNotifier>
#include <QString>

class LinuxEvdevKeys : public QObject {
    Q_OBJECT
public:
    explicit LinuxEvdevKeys(QObject *parent = nullptr);
    ~LinuxEvdevKeys() override;

    bool start(const QString &device);
    void stop();

signals:
    void keyEvent(int qtKey, bool pressed);

private:
    void onReady();
    int mapCode(int code) const;

    int m_fd = -1;
    QSocketNotifier *m_notifier = nullptr;
};
