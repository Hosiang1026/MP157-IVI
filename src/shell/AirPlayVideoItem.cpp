#include "AirPlayVideoItem.hpp"

#include <QMetaObject>
#include <QPainter>
#include <QVariant>

AirPlayVideoItem::AirPlayVideoItem(QQuickItem *parent)
    : QQuickPaintedItem(parent)
{
    setRenderTarget(QQuickPaintedItem::FramebufferObject);
    setOpaquePainting(true);
}

void AirPlayVideoItem::setSession(QObject *session)
{
    if (m_session == session)
        return;
    if (m_session)
        disconnect(m_session, nullptr, this, nullptr);
    m_session = session;
    if (m_session) {
        const QMetaObject *mo = m_session->metaObject();
        if (mo->indexOfSignal("videoFrameChanged()") >= 0)
            connect(m_session, SIGNAL(videoFrameChanged()), this, SLOT(onFrame()), Qt::QueuedConnection);
    }
    emit sessionChanged();
    onFrame();
}

QImage AirPlayVideoItem::readFrame() const
{
    if (!m_session)
        return {};
    QImage frame;
    if (QMetaObject::invokeMethod(m_session, "videoFrame", Qt::DirectConnection, Q_RETURN_ARG(QImage, frame)))
        return frame;
    return m_session->property("videoFrame").value<QImage>();
}

void AirPlayVideoItem::onFrame()
{
    if (!m_session)
        return;
    m_frame = readFrame();
    update();
}

void AirPlayVideoItem::paint(QPainter *painter)
{
    painter->fillRect(boundingRect(), Qt::black);
    if (m_frame.isNull())
        return;
    painter->drawImage(boundingRect(), m_frame);
}
