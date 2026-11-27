#pragma once

#include <QImage>
#include <QMutex>
#include <QObject>
#include <QQuickPaintedItem>

class CarPlayVideoItem : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QObject *session READ session WRITE setSession NOTIFY sessionChanged)
    Q_PROPERTY(qreal contentX READ contentX NOTIFY contentRectChanged)
    Q_PROPERTY(qreal contentY READ contentY NOTIFY contentRectChanged)
    Q_PROPERTY(qreal contentWidth READ contentWidth NOTIFY contentRectChanged)
    Q_PROPERTY(qreal contentHeight READ contentHeight NOTIFY contentRectChanged)
public:
    explicit CarPlayVideoItem(QQuickItem *parent = nullptr);

    QObject *session() const { return m_session; }
    void setSession(QObject *session);
    qreal contentX() const { return m_content.x(); }
    qreal contentY() const { return m_content.y(); }
    qreal contentWidth() const { return m_content.width(); }
    qreal contentHeight() const { return m_content.height(); }

    void paint(QPainter *painter) override;

signals:
    void sessionChanged();
    void contentRectChanged();

protected:
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;

private slots:
    void onFrame();

private:
    void refreshContentRect();
    QImage snapshotFrame() const;
    QImage readFrame() const;

    QObject *m_session = nullptr;
    mutable QMutex m_mutex;
    QImage m_frame;
    QRectF m_content;
};
