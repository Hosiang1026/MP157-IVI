#pragma once

#include <QImage>
#include <QObject>
#include <QQuickPaintedItem>

class AirPlayVideoItem : public QQuickPaintedItem {
    Q_OBJECT
    Q_PROPERTY(QObject *session READ session WRITE setSession NOTIFY sessionChanged)
public:
    explicit AirPlayVideoItem(QQuickItem *parent = nullptr);

    QObject *session() const { return m_session; }
    void setSession(QObject *session);

    void paint(QPainter *painter) override;

signals:
    void sessionChanged();

private slots:
    void onFrame();

private:
    QImage readFrame() const;

    QObject *m_session = nullptr;
    QImage m_frame;
};
