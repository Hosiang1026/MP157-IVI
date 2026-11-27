#pragma once

#include "BluetoothPairAgent.hpp"

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>

class BluetoothMediaHub : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList devices READ devices NOTIFY devicesChanged)
    Q_PROPERTY(QString activeAddress READ activeAddress NOTIFY activeChanged)
    Q_PROPERTY(QString activeName READ activeName NOTIFY activeChanged)
    Q_PROPERTY(bool activeConnected READ activeConnected NOTIFY activeChanged)
    Q_PROPERTY(QString phoneAddress READ phoneAddress NOTIFY phoneChanged)
    Q_PROPERTY(QString phoneName READ phoneName NOTIFY phoneChanged)
    Q_PROPERTY(bool phoneConnected READ phoneConnected NOTIFY phoneChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
    Q_PROPERTY(bool scanning READ scanning NOTIFY scanningChanged)
    Q_PROPERTY(bool connecting READ connecting NOTIFY connectingChanged)
    Q_PROPERTY(bool pairPending READ pairPending NOTIFY pairPendingChanged)
    Q_PROPERTY(QString pairDeviceName READ pairDeviceName NOTIFY pairPendingChanged)
    Q_PROPERTY(QString pairPasskey READ pairPasskey NOTIFY pairPendingChanged)
public:
    explicit BluetoothMediaHub(QObject *parent = nullptr);

    QVariantList devices() const;
    QString activeAddress() const;
    QString activeName() const;
    bool activeConnected() const;
    QString phoneAddress() const;
    QString phoneName() const;
    bool phoneConnected() const;
    QString status() const;
    bool scanning() const;
    bool connecting() const;
    bool pairPending() const;
    QString pairDeviceName() const;
    QString pairPasskey() const;

    Q_INVOKABLE void refresh();
    Q_INVOKABLE void startScan(int timeoutMs = 12000);
    Q_INVOKABLE bool selectDevice(const QString &address);
    Q_INVOKABLE void clearActive();
    Q_INVOKABLE bool selectPhoneDevice(const QString &address);
    Q_INVOKABLE void clearPhone();
    Q_INVOKABLE bool pairDevice(const QString &address);
    Q_INVOKABLE bool connectDevice(const QString &address);
    Q_INVOKABLE void connectDeviceAsync(const QString &address);
    Q_INVOKABLE bool disconnectDevice(const QString &address);
    Q_INVOKABLE void autoReconnect();
    Q_INVOKABLE void acceptPair();
    Q_INVOKABLE void rejectPair();

signals:
    void devicesChanged();
    void activeChanged();
    void phoneChanged();
    void statusChanged();
    void scanningChanged();
    void connectingChanged();
    void connectFinished(bool ok, const QString &message);
    void pairPendingChanged();

private:
    void setStatus(const QString &status);
    void loadSettings();
    void saveSettings() const;
    void routePulseBluez(const QString &address) const;
    bool deviceConnected(const QString &address) const;
    QString deviceName(const QString &address) const;
    void applyDeviceList(const QVariantList &listed);
    void scheduleBootReconnect();
    void maybeRuntimeReconnect();

    QVariantList m_devices;
    QString m_activeAddress;
    QString m_activeName;
    QString m_phoneAddress;
    QString m_phoneName;
    QString m_status;
    bool m_scanning = false;
    bool m_connecting = false;
    bool m_bootReconnectDone = false;
    bool m_autoReconnectWanted = false;
    bool m_reconnectBusy = false;
    qint64 m_lastReconnectMs = 0;
    QTimer m_timer;
    BluetoothPairAgent m_pairAgent;
};
