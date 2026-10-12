#include "NavSession.hpp"

#include "GpsSource.hpp"

#include <cmath>

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QProcess>
#include <QUrl>
#include <QVariantMap>
#include <QtMath>

namespace {

struct DemoStep {
    const char *turn;
    const char *text;
    int speedLimit;
    int distanceM;
};

const DemoStep kDemoSteps[] = {
    {"straight", "沿当前道路直行 800 米", 60, 800},
    {"right", "300 米后右转", 40, 300},
    {"left", "前方 500 米左转", 50, 500},
    {"straight", "保持直行 1.2 公里", 80, 1200},
    {"arrive", "目的地在右侧", 30, 40},
};

constexpr double kMoveMeters = 5.0;
constexpr double kSpeedMps = 1.0 / 3.6;
constexpr double kOffRouteMeters = 60.0;
constexpr int kGuideIntervalMs = 1000;

QString envOr(const char *key, const QString &fallback)
{
    const QByteArray v = qgetenv(key);
    return v.isEmpty() ? fallback : QString::fromUtf8(v).trimmed();
}

QString resolveOsrmBase()
{
    const QString direct = envOr("IVI_OSRM_URL", {});
    if (!direct.isEmpty())
        return direct.endsWith(QLatin1Char('/')) ? direct.chopped(1) : direct;
    const QString host = envOr("IVI_NAS_HOST", {});
    if (host.isEmpty())
        return {};
    return QStringLiteral("http://%1:5000").arg(host);
}

}

NavSession::NavSession(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
    , m_osrmBase(resolveOsrmBase())
    , m_ttsCmd(envOr("IVI_TTS_CMD", {}))
{
    m_demoTimer.setInterval(3500);
    connect(&m_demoTimer, &QTimer::timeout, this, &NavSession::advanceDemo);
    m_guideTimer.setInterval(kGuideIntervalMs);
    connect(&m_guideTimer, &QTimer::timeout, this, [this] { updateGuidanceFromGps(true); });
}

bool NavSession::active() const
{
    return m_active;
}

bool NavSession::routing() const
{
    return m_routing;
}

bool NavSession::usingOsrm() const
{
    return m_usingOsrm;
}

QString NavSession::text() const
{
    if (!m_active)
        return {};
    if (m_remote || m_usingOsrm)
        return m_text;
    QString line = QString::fromUtf8(kDemoSteps[m_demoIndex].text);
    if (m_demoIndex == int(sizeof(kDemoSteps) / sizeof(kDemoSteps[0])) - 1 && !m_destination.isEmpty())
        line = QStringLiteral("到达「%1」").arg(m_destination);
    return line;
}

QString NavSession::turn() const
{
    if (!m_active)
        return {};
    if (m_remote || m_usingOsrm)
        return m_turn;
    return QString::fromUtf8(kDemoSteps[m_demoIndex].turn);
}

int NavSession::speedLimit() const
{
    if (!m_active)
        return 0;
    if (m_remote || m_usingOsrm)
        return m_speedLimit;
    return kDemoSteps[m_demoIndex].speedLimit;
}

QString NavSession::destination() const
{
    return m_destination;
}

int NavSession::etaMin() const
{
    return m_active ? m_etaMin : 0;
}

int NavSession::distanceM() const
{
    if (!m_active)
        return 0;
    if (m_remote || m_usingOsrm)
        return m_distanceM;
    return kDemoSteps[m_demoIndex].distanceM;
}

int NavSession::remainDistanceM() const
{
    if (!m_active)
        return 0;
    if (m_usingOsrm)
        return m_remainDistanceM;
    return distanceM();
}

QVariantList NavSession::routePoints() const
{
    return m_routePoints;
}

QString NavSession::status() const
{
    return m_status;
}

void NavSession::setGpsSource(GpsSource *gps)
{
    if (m_gps == gps)
        return;
    if (m_gps)
        disconnect(m_gps, nullptr, this, nullptr);
    m_gps = gps;
    if (m_gps)
        connect(m_gps, &GpsSource::positionUpdated, this, &NavSession::onGpsUpdated);
}

void NavSession::start()
{
    if (m_hasDest)
        startRouteFrom(m_fromLat, m_fromLon, m_destLat, m_destLon, m_destination, m_waypoints);
    else
        startTo(m_destination.isEmpty() ? QStringLiteral("目的地") : m_destination);
}

void NavSession::startTo(const QString &destination)
{
    abortRouteRequest();
    clearOsrm();
    m_remote = false;
    m_waypoints.clear();
    m_destination = destination.trimmed().isEmpty() ? QStringLiteral("目的地") : destination.trimmed();
    m_demoIndex = 0;
    m_etaMin = 12;
    m_distanceM = kDemoSteps[0].distanceM;
    m_remainDistanceM = m_distanceM;
    m_text.clear();
    m_turn.clear();
    setStatus(m_osrmBase.isEmpty() ? QStringLiteral("演示导航") : QStringLiteral("演示导航（未设目的地坐标）"));
    setActive(true);
    emit stepChanged();
    m_guideTimer.stop();
    m_demoTimer.start();
}

void NavSession::startRoute(double destLat, double destLon, const QString &name)
{
    double fromLat = 30.2741;
    double fromLon = 120.1551;
    if (m_gps && m_gps->hasFix()) {
        fromLat = m_gps->latitude();
        fromLon = m_gps->longitude();
    }
    startRouteFrom(fromLat, fromLon, destLat, destLon, name, {});
}

void NavSession::startRouteFrom(double fromLat, double fromLon, double destLat, double destLon,
                                const QString &name, const QVariantList &waypoints)
{
    m_remote = false;
    m_destination = name.trimmed().isEmpty() ? QStringLiteral("目的地") : name.trimmed();
    m_fromLat = fromLat;
    m_fromLon = fromLon;
    m_destLat = destLat;
    m_destLon = destLon;
    m_waypoints = waypoints;
    m_hasDest = true;
    m_demoTimer.stop();
    m_hasLastMatch = false;
    m_lastAnnounce.clear();

    if (m_osrmBase.isEmpty()) {
        startTo(m_destination);
        return;
    }

    setActive(true);
    requestRoute(fromLat, fromLon, false);
}

void NavSession::stop()
{
    abortRouteRequest();
    m_demoTimer.stop();
    m_guideTimer.stop();
    m_remote = false;
    m_distanceM = 0;
    m_remainDistanceM = 0;
    m_etaMin = 0;
    m_text.clear();
    m_turn.clear();
    clearOsrm();
    setRouting(false);
    setStatus({});
    if (!m_active)
        return;
    setActive(false);
    emit stepChanged();
}

void NavSession::applyRemote(bool active, const QString &text, const QString &turn, int speedLimit,
                             int etaMin, const QString &destination)
{
    abortRouteRequest();
    m_demoTimer.stop();
    m_guideTimer.stop();
    clearOsrm();
    m_remote = true;
    m_text = text;
    m_turn = turn;
    m_speedLimit = qMax(0, speedLimit);
    m_etaMin = qMax(0, etaMin);
    m_distanceM = 0;
    m_remainDistanceM = 0;
    if (!destination.isEmpty())
        m_destination = destination;
    setStatus(QStringLiteral("CarPlay"));
    setActive(active);
    emit stepChanged();
}

void NavSession::advanceDemo()
{
    const int count = int(sizeof(kDemoSteps) / sizeof(kDemoSteps[0]));
    if (m_demoIndex + 1 >= count) {
        stop();
        return;
    }
    ++m_demoIndex;
    m_etaMin = qMax(1, m_etaMin - 2);
    m_distanceM = kDemoSteps[m_demoIndex].distanceM;
    m_remainDistanceM = m_distanceM;
    emit stepChanged();
}

void NavSession::onGpsUpdated()
{
    if (!m_active || !m_usingOsrm || m_remote)
        return;
    updateGuidanceFromGps(true);
}

void NavSession::requestRoute(double fromLat, double fromLon, bool reroute)
{
    if (m_osrmBase.isEmpty() || !m_hasDest)
        return;

    abortRouteRequest();
    setRouting(true);
    setStatus(reroute ? QStringLiteral("重新规划…") : QStringLiteral("规划路线…"));

    QString coords = QStringLiteral("%1,%2").arg(fromLon, 0, 'f', 6).arg(fromLat, 0, 'f', 6);
    for (const QVariant &wpVar : m_waypoints) {
        const QVariantMap wp = wpVar.toMap();
        coords += QStringLiteral(";%1,%2")
                      .arg(wp.value(QStringLiteral("lon")).toDouble(), 0, 'f', 6)
                      .arg(wp.value(QStringLiteral("lat")).toDouble(), 0, 'f', 6);
    }
    coords += QStringLiteral(";%1,%2").arg(m_destLon, 0, 'f', 6).arg(m_destLat, 0, 'f', 6);

    QUrl url(QStringLiteral("%1/route/v1/driving/%2").arg(m_osrmBase, coords));
    url.setQuery(QStringLiteral("overview=full&geometries=geojson&steps=true&annotations=false"));

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("mp157-ivi"));
    req.setTransferTimeout(15000);
    m_routeReply = m_net->get(req);
    connect(m_routeReply, &QNetworkReply::finished, this, [this, reroute] {
        QNetworkReply *reply = m_routeReply;
        m_routeReply = nullptr;
        if (!reply)
            return;
        reply->deleteLater();
        setRouting(false);
        if (reply->error() != QNetworkReply::NoError) {
            setStatus(QStringLiteral("路线失败: %1").arg(reply->errorString()));
            if (!m_usingOsrm)
                startTo(m_destination);
            return;
        }
        applyOsrmJson(reply->readAll(), reroute);
    });
}

void NavSession::abortRouteRequest()
{
    if (!m_routeReply)
        return;
    QNetworkReply *reply = m_routeReply;
    m_routeReply = nullptr;
    reply->disconnect(this);
    reply->abort();
    reply->deleteLater();
    setRouting(false);
}

void NavSession::applyOsrmJson(const QByteArray &body, bool reroute)
{
    const QJsonObject root = QJsonDocument::fromJson(body).object();
    if (root.value(QStringLiteral("code")).toString() != QLatin1String("Ok")) {
        setStatus(QStringLiteral("路线失败: %1").arg(root.value(QStringLiteral("code")).toString()));
        if (!m_usingOsrm)
            startTo(m_destination);
        return;
    }

    const QJsonArray routes = root.value(QStringLiteral("routes")).toArray();
    if (routes.isEmpty()) {
        setStatus(QStringLiteral("无可用路线"));
        if (!m_usingOsrm)
            startTo(m_destination);
        return;
    }

    const QJsonObject route = routes.at(0).toObject();
    m_routeDistanceM = route.value(QStringLiteral("distance")).toDouble();
    m_routeDurationS = route.value(QStringLiteral("duration")).toDouble();
    m_remainDistanceM = int(qRound(m_routeDistanceM));
    m_etaMin = qMax(1, int(qCeil(m_routeDurationS / 60.0)));

    m_routePoints.clear();
    const QJsonArray coords =
        route.value(QStringLiteral("geometry")).toObject().value(QStringLiteral("coordinates")).toArray();
    for (const QJsonValue &c : coords) {
        const QJsonArray pair = c.toArray();
        if (pair.size() < 2)
            continue;
        QVariantMap p;
        p.insert(QStringLiteral("lon"), pair.at(0).toDouble());
        p.insert(QStringLiteral("lat"), pair.at(1).toDouble());
        m_routePoints.append(p);
    }

    m_steps.clear();
    const QJsonArray legs = route.value(QStringLiteral("legs")).toArray();
    for (const QJsonValue &legVal : legs) {
        const QJsonArray steps = legVal.toObject().value(QStringLiteral("steps")).toArray();
        for (const QJsonValue &stepVal : steps) {
            const QJsonObject step = stepVal.toObject();
            const QJsonObject man = step.value(QStringLiteral("maneuver")).toObject();
            const QJsonArray loc = man.value(QStringLiteral("location")).toArray();
            StepInfo info;
            info.turn = turnFromManeuver(man.value(QStringLiteral("type")).toString(),
                                         man.value(QStringLiteral("modifier")).toString());
            info.distanceM = int(qRound(step.value(QStringLiteral("distance")).toDouble()));
            info.durationS = int(qRound(step.value(QStringLiteral("duration")).toDouble()));
            info.lat = loc.size() >= 2 ? loc.at(1).toDouble() : 0;
            info.lon = loc.size() >= 2 ? loc.at(0).toDouble() : 0;
            const QString road = step.value(QStringLiteral("name")).toString().trimmed();
            info.text = zhInstruction(info.turn, road, info.distanceM);
            if (info.turn == QLatin1String("arrive") && !m_destination.isEmpty())
                info.text = QStringLiteral("到达「%1」").arg(m_destination);
            m_steps.append(info);
        }
    }

    m_stepIndex = 0;
    m_usingOsrm = true;
    emit usingOsrmChanged();
    emit routeChanged();
    setStatus(reroute ? QStringLiteral("已重新规划") : QStringLiteral("OSRM 导航中"));
    setActive(true);
    m_demoTimer.stop();
    m_guideTimer.start();
    updateGuidanceFromGps(false);
    if (!m_steps.isEmpty())
        maybeAnnounce(m_steps.first().text);
}

void NavSession::updateGuidanceFromGps(bool allowNetwork)
{
    if (!m_usingOsrm || m_steps.isEmpty())
        return;

    double lat = m_destLat;
    double lon = m_destLon;
    double speed = 0;
    if (m_gps && m_gps->hasFix()) {
        lat = m_gps->latitude();
        lon = m_gps->longitude();
        speed = m_gps->speedMps();
    }

    double moved = kMoveMeters + 1.0;
    if (m_hasLastMatch)
        moved = haversineM(m_lastMatchLat, m_lastMatchLon, lat, lon);
    const bool moving = speed >= kSpeedMps || moved >= kMoveMeters;
    if (!moving && allowNetwork)
        return;

    m_lastMatchLat = lat;
    m_lastMatchLon = lon;
    m_hasLastMatch = true;

    double minDist = 1e18;
    if (m_routePoints.size() >= 2) {
        for (int i = 0; i + 1 < m_routePoints.size(); ++i) {
            const auto a = m_routePoints.at(i).toMap();
            const auto b = m_routePoints.at(i + 1).toMap();
            minDist = qMin(minDist,
                           pointToSegmentM(lat, lon, a.value(QStringLiteral("lat")).toDouble(),
                                           a.value(QStringLiteral("lon")).toDouble(),
                                           b.value(QStringLiteral("lat")).toDouble(),
                                           b.value(QStringLiteral("lon")).toDouble()));
        }
    }

    if (allowNetwork && moving && minDist > kOffRouteMeters && !m_routing) {
        requestRoute(lat, lon, true);
        return;
    }

    int best = m_stepIndex;
    double bestD = 1e18;
    for (int i = m_stepIndex; i < m_steps.size(); ++i) {
        const double d = haversineM(lat, lon, m_steps[i].lat, m_steps[i].lon);
        if (d < bestD) {
            bestD = d;
            best = i;
        }
        if (d < 35.0 && i + 1 < m_steps.size())
            best = i + 1;
    }
    m_stepIndex = qBound(0, best, m_steps.size() - 1);
    const StepInfo &cur = m_steps[m_stepIndex];
    m_turn = cur.turn;
    m_distanceM = int(qMax(0.0, haversineM(lat, lon, cur.lat, cur.lon)));
    m_text = zhInstruction(cur.turn, {}, m_distanceM);
    if (cur.turn == QLatin1String("arrive"))
        m_text = QStringLiteral("到达「%1」").arg(m_destination);

    double remain = 0;
    for (int i = m_stepIndex; i < m_steps.size(); ++i)
        remain += m_steps[i].distanceM;
    m_remainDistanceM = int(qRound(remain));
    double remainS = 0;
    for (int i = m_stepIndex; i < m_steps.size(); ++i)
        remainS += m_steps[i].durationS;
    m_etaMin = qMax(1, int(qCeil(remainS / 60.0)));
    m_speedLimit = 0;

    emit stepChanged();
    if (m_distanceM <= 300 || cur.turn == QLatin1String("arrive"))
        maybeAnnounce(m_text);

    if (cur.turn == QLatin1String("arrive") && m_distanceM < 25)
        stop();
}

void NavSession::setRouting(bool on)
{
    if (m_routing == on)
        return;
    m_routing = on;
    emit routingChanged();
}

void NavSession::setStatus(const QString &s)
{
    if (m_status == s)
        return;
    m_status = s;
    emit statusChanged();
}

void NavSession::setActive(bool on)
{
    if (m_active == on)
        return;
    m_active = on;
    emit activeChanged();
}

void NavSession::clearOsrm()
{
    const bool had = m_usingOsrm || !m_routePoints.isEmpty();
    m_usingOsrm = false;
    m_steps.clear();
    m_routePoints.clear();
    m_stepIndex = 0;
    m_routeDistanceM = 0;
    m_routeDurationS = 0;
    if (had) {
        emit usingOsrmChanged();
        emit routeChanged();
    }
}

void NavSession::maybeAnnounce(const QString &line)
{
    const QString t = line.trimmed();
    if (t.isEmpty() || t == m_lastAnnounce)
        return;
    m_lastAnnounce = t;
    emit announce(t);
    speak(t);
}

void NavSession::speak(const QString &line)
{
    if (m_ttsCmd.isEmpty())
        return;
    QString cmd = m_ttsCmd;
    cmd.replace(QStringLiteral("%text%"), line);
    QProcess::startDetached(cmd);
}

QString NavSession::turnFromManeuver(const QString &type, const QString &modifier)
{
    if (type == QLatin1String("arrive") || type == QLatin1String("notification"))
        return QStringLiteral("arrive");
    if (modifier.contains(QLatin1String("left")))
        return QStringLiteral("left");
    if (modifier.contains(QLatin1String("right")))
        return QStringLiteral("right");
    if (type == QLatin1String("uturn"))
        return QStringLiteral("left");
    return QStringLiteral("straight");
}

QString NavSession::zhInstruction(const QString &turn, const QString &road, int distanceM)
{
    QString dist;
    if (distanceM >= 1000)
        dist = QStringLiteral("%1公里").arg(distanceM / 1000.0, 0, 'f', 1);
    else
        dist = QStringLiteral("%1米").arg(qMax(0, distanceM));

    QString action = QStringLiteral("直行");
    if (turn == QLatin1String("left"))
        action = QStringLiteral("左转");
    else if (turn == QLatin1String("right"))
        action = QStringLiteral("右转");
    else if (turn == QLatin1String("arrive"))
        return QStringLiteral("即将到达目的地");

    if (!road.isEmpty())
        return QStringLiteral("%1后%2进入%3").arg(dist, action, road);
    return QStringLiteral("%1后%2").arg(dist, action);
}

double NavSession::haversineM(double lat1, double lon1, double lat2, double lon2)
{
    constexpr double R = 6371000.0;
    const double p1 = qDegreesToRadians(lat1);
    const double p2 = qDegreesToRadians(lat2);
    const double dphi = qDegreesToRadians(lat2 - lat1);
    const double dl = qDegreesToRadians(lon2 - lon1);
    const double a = std::sin(dphi / 2) * std::sin(dphi / 2)
        + std::cos(p1) * std::cos(p2) * std::sin(dl / 2) * std::sin(dl / 2);
    return 2 * R * std::atan2(std::sqrt(a), std::sqrt(1 - a));
}

double NavSession::pointToSegmentM(double lat, double lon, double aLat, double aLon, double bLat, double bLon)
{
    const double ab = haversineM(aLat, aLon, bLat, bLon);
    if (ab < 1.0)
        return haversineM(lat, lon, aLat, aLon);
    const double ax = (lon - aLon) * std::cos(qDegreesToRadians(aLat));
    const double ay = lat - aLat;
    const double bx = (bLon - aLon) * std::cos(qDegreesToRadians(aLat));
    const double by = bLat - aLat;
    double t = (ax * bx + ay * by) / (bx * bx + by * by);
    t = qBound(0.0, t, 1.0);
    const double cLat = aLat + t * (bLat - aLat);
    const double cLon = aLon + t * (bLon - aLon);
    return haversineM(lat, lon, cLat, cLon);
}
