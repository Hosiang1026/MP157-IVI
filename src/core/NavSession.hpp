#pragma once

#include <QObject>
#include <QString>
#include <QTimer>
#include <QVariantList>
#include <QVector>

class GpsSource;
class QNetworkAccessManager;
class QNetworkReply;

class NavSession : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool active READ active NOTIFY activeChanged)
    Q_PROPERTY(bool routing READ routing NOTIFY routingChanged)
    Q_PROPERTY(bool usingOsrm READ usingOsrm NOTIFY usingOsrmChanged)
    Q_PROPERTY(QString text READ text NOTIFY stepChanged)
    Q_PROPERTY(QString turn READ turn NOTIFY stepChanged)
    Q_PROPERTY(int speedLimit READ speedLimit NOTIFY stepChanged)
    Q_PROPERTY(QString destination READ destination NOTIFY stepChanged)
    Q_PROPERTY(int etaMin READ etaMin NOTIFY stepChanged)
    Q_PROPERTY(int distanceM READ distanceM NOTIFY stepChanged)
    Q_PROPERTY(int remainDistanceM READ remainDistanceM NOTIFY stepChanged)
    Q_PROPERTY(QVariantList routePoints READ routePoints NOTIFY routeChanged)
    Q_PROPERTY(QString status READ status NOTIFY statusChanged)
public:
    explicit NavSession(QObject *parent = nullptr);

    bool active() const;
    bool routing() const;
    bool usingOsrm() const;
    QString text() const;
    QString turn() const;
    int speedLimit() const;
    QString destination() const;
    int etaMin() const;
    int distanceM() const;
    int remainDistanceM() const;
    QVariantList routePoints() const;
    QString status() const;

    void setGpsSource(GpsSource *gps);

    Q_INVOKABLE void start();
    Q_INVOKABLE void startTo(const QString &destination);
    Q_INVOKABLE void startRoute(double destLat, double destLon, const QString &name);
    Q_INVOKABLE void startRouteFrom(double fromLat, double fromLon, double destLat, double destLon,
                                    const QString &name, const QVariantList &waypoints = {});
    Q_INVOKABLE void stop();
    Q_INVOKABLE void applyRemote(bool active, const QString &text, const QString &turn, int speedLimit,
                                 int etaMin, const QString &destination);

signals:
    void activeChanged();
    void routingChanged();
    void usingOsrmChanged();
    void stepChanged();
    void routeChanged();
    void statusChanged();
    void announce(const QString &text);

private:
    struct StepInfo {
        QString turn;
        QString text;
        double lat = 0;
        double lon = 0;
        int distanceM = 0;
        int durationS = 0;
    };

    void advanceDemo();
    void onGpsUpdated();
    void requestRoute(double fromLat, double fromLon, bool reroute);
    void abortRouteRequest();
    void applyOsrmJson(const QByteArray &body, bool reroute);
    void updateGuidanceFromGps(bool allowNetwork);
    void setRouting(bool on);
    void setStatus(const QString &s);
    void setActive(bool on);
    void clearOsrm();
    void maybeAnnounce(const QString &line);
    void speak(const QString &line);
    static QString turnFromManeuver(const QString &type, const QString &modifier);
    static QString zhInstruction(const QString &turn, const QString &road, int distanceM);
    static double haversineM(double lat1, double lon1, double lat2, double lon2);
    static double pointToSegmentM(double lat, double lon, double aLat, double aLon, double bLat, double bLon);

    GpsSource *m_gps = nullptr;
    QNetworkAccessManager *m_net = nullptr;
    QNetworkReply *m_routeReply = nullptr;
    QTimer m_demoTimer;
    QTimer m_guideTimer;
    QString m_osrmBase;
    QString m_ttsCmd;

    bool m_active = false;
    bool m_remote = false;
    bool m_routing = false;
    bool m_usingOsrm = false;
    int m_demoIndex = 0;
    int m_etaMin = 0;
    int m_speedLimit = 0;
    int m_distanceM = 0;
    int m_remainDistanceM = 0;
    int m_stepIndex = 0;
    QString m_destination;
    QString m_text;
    QString m_turn;
    QString m_status;
    QString m_lastAnnounce;
    double m_fromLat = 0;
    double m_fromLon = 0;
    double m_destLat = 0;
    double m_destLon = 0;
    bool m_hasDest = false;
    QVariantList m_waypoints;
    double m_lastMatchLat = 0;
    double m_lastMatchLon = 0;
    bool m_hasLastMatch = false;
    QVariantList m_routePoints;
    QVector<StepInfo> m_steps;
    double m_routeDistanceM = 0;
    double m_routeDurationS = 0;
};
