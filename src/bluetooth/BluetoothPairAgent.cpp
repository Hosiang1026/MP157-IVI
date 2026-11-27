#include "BluetoothPairAgent.hpp"

#include <QProcess>
#include <QRegularExpression>
#include <QTimer>

BluetoothPairAgent::BluetoothPairAgent(QObject *parent)
    : QObject(parent)
{
#if defined(Q_OS_LINUX)
    QProcess::execute(QStringLiteral("killall"), {QStringLiteral("-9"), QStringLiteral("bt-agent")});
    QProcess::execute(QStringLiteral("bluetoothctl"), {QStringLiteral("power"), QStringLiteral("on")});
    QProcess::execute(QStringLiteral("bluetoothctl"), {QStringLiteral("pairable"), QStringLiteral("on")});
    QProcess::execute(QStringLiteral("bluetoothctl"), {QStringLiteral("discoverable"), QStringLiteral("on")});
    QTimer::singleShot(500, this, &BluetoothPairAgent::startAgent);
    QTimer::singleShot(4000, this, [this]() {
        if (!m_proc || m_proc->state() != QProcess::Running)
            startAgent();
    });
#endif
}

BluetoothPairAgent::~BluetoothPairAgent()
{
    if (m_proc) {
        m_proc->write("quit\n");
        m_proc->kill();
        m_proc->waitForFinished(1000);
    }
}

void BluetoothPairAgent::startAgent()
{
#if defined(Q_OS_LINUX)
    if (m_proc) {
        m_proc->disconnect();
        m_proc->kill();
        m_proc->deleteLater();
        m_proc = nullptr;
    }
    m_proc = new QProcess(this);
    m_proc->setProcessChannelMode(QProcess::MergedChannels);
    connect(m_proc, &QProcess::readyRead, this, &BluetoothPairAgent::onReadyRead);
    connect(m_proc, &QProcess::finished, this, [this](int, QProcess::ExitStatus) {
        QTimer::singleShot(1500, this, &BluetoothPairAgent::startAgent);
    });
    m_proc->start(QStringLiteral("bluetoothctl"), QStringList());
    if (!m_proc->waitForStarted(3000))
        return;
    m_proc->write("power on\n");
    m_proc->write("pairable on\n");
    m_proc->write("discoverable on\n");
    m_proc->write("agent DisplayYesNo\n");
    m_proc->write("default-agent\n");
#endif
}

void BluetoothPairAgent::onReadyRead()
{
    if (!m_proc)
        return;
    m_buf += m_proc->readAll();
    QString text = QString::fromUtf8(m_buf);
    text.remove(QRegularExpression(QStringLiteral("\x1B\\[[0-9;]*[A-Za-z]")));
    text.remove(QChar(0x01));
    text.remove(QChar(0x02));

    // Confirm passkey 123456 (yes/no):
    static const QRegularExpression re(
        QStringLiteral("Confirm passkey\\s+(\\d{4,6}).*\\(yes/no\\)"),
        QRegularExpression::CaseInsensitiveOption | QRegularExpression::DotMatchesEverythingOption);
    const QRegularExpressionMatch m = re.match(text);
    if (m.hasMatch() && !m_awaitingAnswer) {
        m_passkey = m.captured(1);
        while (m_passkey.size() < 6)
            m_passkey.prepend(QLatin1Char('0'));
        m_deviceName = QStringLiteral("手机");
        static const QRegularExpression nameRe(
            QStringLiteral("\\[.*\\]\\s*Device\\s+[0-9A-F:]{17}\\s+(.+)"),
            QRegularExpression::CaseInsensitiveOption);
        auto names = nameRe.globalMatch(text);
        QString lastName;
        while (names.hasNext())
            lastName = names.next().captured(1).trimmed();
        if (!lastName.isEmpty())
            m_deviceName = lastName;
        m_awaitingAnswer = true;
        m_pending = true;
        m_buf.clear();
        emit pendingChanged();
        return;
    }

    if (m_buf.size() > 8192)
        m_buf = m_buf.right(4096);
}

void BluetoothPairAgent::clearPendingUi()
{
    m_pending = false;
    m_awaitingAnswer = false;
    m_deviceName.clear();
    m_passkey.clear();
    emit pendingChanged();
}

void BluetoothPairAgent::answer(bool yes)
{
    if (!m_awaitingAnswer)
        return;
    if (m_proc && m_proc->state() == QProcess::Running)
        m_proc->write(yes ? "yes\n" : "no\n");
    clearPendingUi();
}

void BluetoothPairAgent::accept()
{
    answer(true);
}

void BluetoothPairAgent::reject()
{
    answer(false);
}
