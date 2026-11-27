#pragma once

#include <QObject>
#include <QString>

class QProcess;

class BluetoothPairAgent : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool pending READ pending NOTIFY pendingChanged)
    Q_PROPERTY(QString deviceName READ deviceName NOTIFY pendingChanged)
    Q_PROPERTY(QString passkey READ passkey NOTIFY pendingChanged)
public:
    explicit BluetoothPairAgent(QObject *parent = nullptr);
    ~BluetoothPairAgent() override;

    bool pending() const { return m_pending; }
    QString deviceName() const { return m_deviceName; }
    QString passkey() const { return m_passkey; }

    Q_INVOKABLE void accept();
    Q_INVOKABLE void reject();

signals:
    void pendingChanged();

private:
    void startAgent();
    void onReadyRead();
    void clearPendingUi();
    void answer(bool yes);

    QProcess *m_proc = nullptr;
    QByteArray m_buf;
    bool m_pending = false;
    bool m_awaitingAnswer = false;
    QString m_deviceName;
    QString m_passkey;
};
