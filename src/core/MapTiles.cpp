#include "MapTiles.hpp"

#include "GpsSource.hpp"

#include <cmath>

#include <QtMath>
#include <QCoreApplication>
#include <QDir>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrl>
#include <QUrlQuery>
#include <QVariantMap>

namespace {
constexpr int kTileSize = 256;
constexpr char kDefaultRemote[] =
    "http://127.0.0.1:8080/data/hangzhou/{z}/{x}/{y}.png";
}

QString MapTiles::envOr(const char *key, const QString &fallback)
{
    const QByteArray v = qgetenv(key);
    return v.isEmpty() ? fallback : QString::fromUtf8(v).trimmed();
}

QString MapTiles::resolveTileTemplate()
{
    const QString direct = envOr("IVI_TILE_URL", {});
    if (!direct.isEmpty())
        return direct;
    const QString host = envOr("IVI_NAS_HOST", {});
    if (!host.isEmpty())
        return QStringLiteral("http://%1:8080/data/hangzhou/{z}/{x}/{y}.png").arg(host);
    return QString::fromLatin1(kDefaultRemote);
}

QString MapTiles::resolvePhotonUrl()
{
    const QString direct = envOr("IVI_PHOTON_URL", {});
    if (!direct.isEmpty())
        return direct.endsWith(QLatin1Char('/')) ? direct.chopped(1) : direct;
    const QString host = envOr("IVI_NAS_HOST", {});
    if (!host.isEmpty())
        return QStringLiteral("http://%1:2322").arg(host);
    return {};
}

MapTiles::MapTiles(QObject *parent)
    : QObject(parent)
    , m_net(new QNetworkAccessManager(this))
    , m_remoteTemplate(resolveTileTemplate())
    , m_photonUrl(resolvePhotonUrl())
{
    m_tileRoot = detectTileRoot();
    m_hasLocal = QDir(m_tileRoot).exists();
    rebuildMarkers();
    probeRemote();
}

QString MapTiles::tileRoot() const { return m_tileRoot; }

QString MapTiles::tileSource() const
{
    if (m_useRemote)
        return QStringLiteral("TileServer");
    if (m_hasLocal)
        return QStringLiteral("本地瓦片");
    return QStringLiteral("无底图");
}

bool MapTiles::useRemote() const { return m_useRemote; }
int MapTiles::tileSize() const { return kTileSize; }
int MapTiles::zoom() const { return m_zoom; }
int MapTiles::minZoom() const { return m_minZoom; }
int MapTiles::maxZoom() const { return m_maxZoom; }
double MapTiles::centerLat() const { return m_centerLat; }
double MapTiles::centerLon() const { return m_centerLon; }
double MapTiles::vehicleLat() const { return m_vehicleLat; }
double MapTiles::vehicleLon() const { return m_vehicleLon; }
QVariantList MapTiles::markers() const { return m_markers; }
bool MapTiles::hasTiles() const { return m_useRemote || m_hasLocal; }
QString MapTiles::originName() const { return m_originName; }
double MapTiles::originLat() const { return m_originLat; }
double MapTiles::originLon() const { return m_originLon; }
bool MapTiles::originIsCurrent() const { return m_originIsCurrent; }
QString MapTiles::destinationName() const { return m_destName; }
double MapTiles::destinationLat() const { return m_destLat; }
double MapTiles::destinationLon() const { return m_destLon; }
bool MapTiles::hasDestination() const { return m_hasDest; }
QVariantList MapTiles::waypoints() const { return m_waypoints; }
QString MapTiles::searchRole() const { return m_searchRole; }
bool MapTiles::canNavigate() const { return m_hasDest; }
QString MapTiles::photonUrl() const { return m_photonUrl; }
QVariantList MapTiles::searchResults() const { return m_searchResults; }
bool MapTiles::searching() const { return m_searching; }

void MapTiles::setGpsSource(GpsSource *gps)
{
    if (m_gps == gps)
        return;
    if (m_gps)
        disconnect(m_gps, nullptr, this, nullptr);
    m_gps = gps;
    if (m_gps) {
        connect(m_gps, &GpsSource::positionUpdated, this, &MapTiles::syncFromGps);
        syncFromGps();
    }
}

void MapTiles::setZoom(int z)
{
    z = qBound(m_minZoom, z, m_maxZoom);
    if (z == m_zoom)
        return;
    m_zoom = z;
    emit viewChanged();
}

void MapTiles::setSearchRole(const QString &role)
{
    QString r = role.trimmed();
    if (r != QLatin1String("origin") && r != QLatin1String("waypoint"))
        r = QStringLiteral("destination");
    if (m_searchRole == r)
        return;
    m_searchRole = r;
    clearSearch();
    emit searchRoleChanged();
}

void MapTiles::setCenter(double lat, double lon)
{
    lat = clampLat(lat);
    lon = wrapLon(lon);
    if (qFuzzyCompare(lat, m_centerLat) && qFuzzyCompare(lon, m_centerLon))
        return;
    m_centerLat = lat;
    m_centerLon = lon;
    emit viewChanged();
}

void MapTiles::panByPixels(double dx, double dy)
{
    const QPointF world = latLonToWorld(m_centerLat, m_centerLon, m_zoom);
    const QPointF next = worldToLatLon(world.x() - dx, world.y() - dy, m_zoom);
    setCenter(next.x(), next.y());
}

void MapTiles::zoomIn() { setZoom(m_zoom + 1); }
void MapTiles::zoomOut() { setZoom(m_zoom - 1); }
void MapTiles::centerOnVehicle() { setCenter(m_vehicleLat, m_vehicleLon); }

void MapTiles::setVehiclePosition(double lat, double lon)
{
    lat = clampLat(lat);
    lon = wrapLon(lon);
    if (qFuzzyCompare(lat, m_vehicleLat) && qFuzzyCompare(lon, m_vehicleLon))
        return;
    m_vehicleLat = lat;
    m_vehicleLon = lon;
    if (m_originIsCurrent) {
        m_originLat = lat;
        m_originLon = lon;
        emit originChanged();
    }
    rebuildMarkers();
    emit vehicleChanged();
}

void MapTiles::syncFromGps()
{
    if (!m_gps || !m_gps->hasFix())
        return;
    setVehiclePosition(m_gps->latitude(), m_gps->longitude());
}

void MapTiles::searchPlaces(const QString &query)
{
    const QString trimmed = query.trimmed();
    if (trimmed.isEmpty()) {
        clearSearch();
        return;
    }
    setSearching(true);
    if (!m_photonUrl.isEmpty())
        searchPhoton(trimmed);
    else
        searchOpenMeteo(trimmed);
}

void MapTiles::searchPhoton(const QString &query)
{
    QUrl url(m_photonUrl + QStringLiteral("/api"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("q"), query);
    q.addQueryItem(QStringLiteral("limit"), QStringLiteral("8"));
    q.addQueryItem(QStringLiteral("lang"), QStringLiteral("zh"));
    url.setQuery(q);

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("mp157-ivi"));
    req.setTransferTimeout(8000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply, query] {
        reply->deleteLater();
        QVariantList results;
        if (reply->error() == QNetworkReply::NoError) {
            const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
            const QJsonArray features = root.value(QStringLiteral("features")).toArray();
            for (const QJsonValue &item : features) {
                const QJsonObject feat = item.toObject();
                const QJsonObject props = feat.value(QStringLiteral("properties")).toObject();
                const QJsonArray coords =
                    feat.value(QStringLiteral("geometry")).toObject().value(QStringLiteral("coordinates")).toArray();
                if (coords.size() < 2)
                    continue;
                QString name = props.value(QStringLiteral("name")).toString().trimmed();
                if (name.isEmpty())
                    name = props.value(QStringLiteral("street")).toString().trimmed();
                if (name.isEmpty())
                    continue;
                const QString city = props.value(QStringLiteral("city")).toString().trimmed();
                const QString state = props.value(QStringLiteral("state")).toString().trimmed();
                QString label = name;
                if (!city.isEmpty() && city != name)
                    label += QStringLiteral(" · ") + city;
                else if (!state.isEmpty() && state != name)
                    label += QStringLiteral(" · ") + state;
                QVariantMap map;
                map.insert(QStringLiteral("name"), name);
                map.insert(QStringLiteral("label"), label);
                map.insert(QStringLiteral("lat"), coords.at(1).toDouble());
                map.insert(QStringLiteral("lon"), coords.at(0).toDouble());
                results.append(map);
            }
        }
        if (results.isEmpty()) {
            searchOpenMeteo(query);
            return;
        }
        applySearchResults(results);
    });
}

void MapTiles::searchOpenMeteo(const QString &query)
{
    QUrl url(QStringLiteral("https://geocoding-api.open-meteo.com/v1/search"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("name"), query);
    q.addQueryItem(QStringLiteral("count"), QStringLiteral("8"));
    q.addQueryItem(QStringLiteral("language"), QStringLiteral("zh"));
    q.addQueryItem(QStringLiteral("format"), QStringLiteral("json"));
    url.setQuery(q);

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("mp157-ivi"));
    req.setTransferTimeout(8000);
    QNetworkReply *reply = m_net->get(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        QVariantList results;
        if (reply->error() == QNetworkReply::NoError) {
            const QJsonObject root = QJsonDocument::fromJson(reply->readAll()).object();
            const QJsonArray arr = root.value(QStringLiteral("results")).toArray();
            for (const QJsonValue &item : arr) {
                const QJsonObject obj = item.toObject();
                QString name = obj.value(QStringLiteral("name")).toString().trimmed();
                if (name.isEmpty())
                    continue;
                const QString admin = obj.value(QStringLiteral("admin1")).toString().trimmed();
                const QString country = obj.value(QStringLiteral("country")).toString().trimmed();
                QString label = name;
                if (!admin.isEmpty() && admin != name)
                    label += QStringLiteral(" · ") + admin;
                else if (!country.isEmpty())
                    label += QStringLiteral(" · ") + country;
                QVariantMap map;
                map.insert(QStringLiteral("name"), name);
                map.insert(QStringLiteral("label"), label);
                map.insert(QStringLiteral("lat"), obj.value(QStringLiteral("latitude")).toDouble());
                map.insert(QStringLiteral("lon"), obj.value(QStringLiteral("longitude")).toDouble());
                results.append(map);
            }
        }
        applySearchResults(results);
    });
}

void MapTiles::applySearchResults(const QVariantList &results)
{
    m_searchResults = results;
    setSearching(false);
    emit searchResultsChanged();
}

void MapTiles::clearSearch()
{
    if (m_searchResults.isEmpty())
        return;
    m_searchResults.clear();
    emit searchResultsChanged();
}

void MapTiles::pickSearchResult(const QString &name, double lat, double lon)
{
    if (m_searchRole == QLatin1String("origin"))
        setOriginPlace(name, lat, lon);
    else if (m_searchRole == QLatin1String("waypoint"))
        addWaypoint(name, lat, lon);
    else
        setDestinationPlace(name, lat, lon);
    setSearchRole(QStringLiteral("destination"));
}

void MapTiles::setOriginCurrent()
{
    m_originIsCurrent = true;
    m_originName = QStringLiteral("当前位置");
    m_originLat = m_vehicleLat;
    m_originLon = m_vehicleLon;
    rebuildMarkers();
    emit originChanged();
}

void MapTiles::setOriginPlace(const QString &name, double lat, double lon)
{
    m_originIsCurrent = false;
    m_originName = name.trimmed().isEmpty() ? QStringLiteral("出发点") : name.trimmed();
    m_originLat = clampLat(lat);
    m_originLon = wrapLon(lon);
    setZoom(qMin(m_maxZoom, qMax(m_zoom, 14)));
    setCenter(m_originLat, m_originLon);
    rebuildMarkers();
    clearSearch();
    emit originChanged();
}

void MapTiles::setDestinationPlace(const QString &name, double lat, double lon)
{
    m_destName = name.trimmed().isEmpty() ? QStringLiteral("目的地") : name.trimmed();
    m_destLat = clampLat(lat);
    m_destLon = wrapLon(lon);
    m_hasDest = true;
    setZoom(qMin(m_maxZoom, qMax(m_zoom, 14)));
    setCenter(m_destLat, m_destLon);
    rebuildMarkers();
    clearSearch();
    emit destinationChanged();
}

void MapTiles::clearDestination()
{
    if (!m_hasDest)
        return;
    m_hasDest = false;
    m_destName.clear();
    rebuildMarkers();
    emit destinationChanged();
}

void MapTiles::addWaypoint(const QString &name, double lat, double lon)
{
    if (m_waypoints.size() >= 5)
        return;
    QVariantMap wp;
    wp.insert(QStringLiteral("name"), name.trimmed().isEmpty() ? QStringLiteral("途径点") : name.trimmed());
    wp.insert(QStringLiteral("lat"), clampLat(lat));
    wp.insert(QStringLiteral("lon"), wrapLon(lon));
    m_waypoints.append(wp);
    rebuildMarkers();
    clearSearch();
    emit waypointsChanged();
}

void MapTiles::removeWaypoint(int index)
{
    if (index < 0 || index >= m_waypoints.size())
        return;
    m_waypoints.removeAt(index);
    rebuildMarkers();
    emit waypointsChanged();
}

void MapTiles::clearWaypoints()
{
    if (m_waypoints.isEmpty())
        return;
    m_waypoints.clear();
    rebuildMarkers();
    emit waypointsChanged();
}

void MapTiles::goToPlace(const QString &name, double lat, double lon)
{
    setDestinationPlace(name, lat, lon);
}

void MapTiles::stepTowardDestination(qreal factor)
{
    if (!m_hasDest)
        return;
    factor = qBound(0.01, factor, 1.0);
    const double lat = m_vehicleLat + (m_destLat - m_vehicleLat) * factor;
    const double lon = m_vehicleLon + (m_destLon - m_vehicleLon) * factor;
    setVehiclePosition(lat, lon);
    setCenter(lat, lon);
}

void MapTiles::refreshTileSource() { probeRemote(); }

void MapTiles::setSearching(bool on)
{
    if (m_searching == on)
        return;
    m_searching = on;
    emit searchingChanged();
}

void MapTiles::probeRemote()
{
    if (m_remoteTemplate.isEmpty())
        return;

    const QUrl url(formatTemplate(m_remoteTemplate, 14, 13659, 6745));
    if (!url.isValid() || url.scheme().isEmpty())
        return;

    QNetworkRequest req(url);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("mp157-ivi"));
    req.setTransferTimeout(2500);
    QNetworkReply *reply = m_net->head(req);
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        reply->deleteLater();
        const bool ok = reply->error() == QNetworkReply::NoError
            && reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt() == 200;
        const int minZ = ok ? 12 : 12;
        const int maxZ = ok ? 16 : 16;
        bool rangeChanged = false;
        if (m_minZoom != minZ || m_maxZoom != maxZ) {
            m_minZoom = minZ;
            m_maxZoom = maxZ;
            rangeChanged = true;
            m_zoom = qBound(m_minZoom, m_zoom, m_maxZoom);
        }
        if (ok != m_useRemote) {
            m_useRemote = ok;
            emit tileSourceChanged();
            emit viewChanged();
        }
        if (rangeChanged)
            emit zoomRangeChanged();
    });
}

QString MapTiles::tileUrl(int z, int x, int y) const
{
    if (m_useRemote && !m_remoteTemplate.isEmpty())
        return formatTemplate(m_remoteTemplate, z, x, y);
    const QString path = tileFilePath(z, x, y);
    if (!QFileInfo::exists(path))
        return {};
    return QUrl::fromLocalFile(path).toString();
}

bool MapTiles::tileExists(int z, int x, int y) const
{
    if (m_useRemote)
        return true;
    return QFileInfo::exists(tileFilePath(z, x, y));
}

QPointF MapTiles::latLonToWorld(double lat, double lon, int z) const
{
    lat = clampLat(lat);
    lon = wrapLon(lon);
    const qreal n = worldSize(z);
    const qreal x = (lon + 180.0) / 360.0 * n;
    const qreal latRad = qDegreesToRadians(lat);
    const qreal y = (1.0 - qLn(qTan(latRad) + 1.0 / qCos(latRad)) / M_PI) / 2.0 * n;
    return {x, y};
}

QPointF MapTiles::worldToLatLon(double wx, double wy, int z) const
{
    const qreal n = worldSize(z);
    wx = std::fmod(wx, n);
    if (wx < 0)
        wx += n;
    wy = qBound(0.0, wy, n);
    const qreal lon = wx / n * 360.0 - 180.0;
    const qreal latRad = std::atan(std::sinh(M_PI * (1.0 - 2.0 * wy / n)));
    return {qRadiansToDegrees(latRad), lon};
}

qreal MapTiles::worldSize(int z) const
{
    return qreal(kTileSize) * qreal(1 << qBound(0, z, 22));
}

int MapTiles::tileCount(int z) const
{
    return 1 << qBound(0, z, 22);
}

QString MapTiles::detectTileRoot() const
{
    const QString appDir = QCoreApplication::applicationDirPath();
    const QString iviRoot = qEnvironmentVariable("IVI_ROOT").trimmed();
    QStringList candidates = {
        QDir(appDir).filePath(QStringLiteral("maps/tiles")),
        QDir(appDir).filePath(QStringLiteral("../share/mp157-ivi/maps/tiles")),
    };
    if (!iviRoot.isEmpty())
        candidates.prepend(QDir(iviRoot).filePath(QStringLiteral("maps/tiles")));
    for (const QString &candidate : candidates) {
        const QString root = QDir(candidate).absolutePath();
        QDir dir(root);
        if (!dir.exists())
            continue;
        const QStringList zooms = dir.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
        if (!zooms.isEmpty())
            return root;
    }
    return QDir(appDir).filePath(QStringLiteral("maps/tiles"));
}

QString MapTiles::tileFilePath(int z, int x, int y) const
{
    return QDir(m_tileRoot).filePath(QStringLiteral("%1/%2/%3.png").arg(z).arg(x).arg(y));
}

QString MapTiles::formatTemplate(const QString &tmpl, int z, int x, int y) const
{
    QString out = tmpl;
    out.replace(QStringLiteral("{z}"), QString::number(z));
    out.replace(QStringLiteral("{x}"), QString::number(x));
    out.replace(QStringLiteral("{y}"), QString::number(y));
    return out;
}

void MapTiles::rebuildMarkers()
{
    QVariantList list;

    QVariantMap car;
    car.insert(QStringLiteral("id"), QStringLiteral("vehicle"));
    car.insert(QStringLiteral("name"), QStringLiteral("本车"));
    car.insert(QStringLiteral("lat"), m_vehicleLat);
    car.insert(QStringLiteral("lon"), m_vehicleLon);
    car.insert(QStringLiteral("color"), QStringLiteral("#007AFF"));
    list.append(car);

    if (!m_originIsCurrent) {
        QVariantMap o;
        o.insert(QStringLiteral("id"), QStringLiteral("origin"));
        o.insert(QStringLiteral("name"), m_originName);
        o.insert(QStringLiteral("lat"), m_originLat);
        o.insert(QStringLiteral("lon"), m_originLon);
        o.insert(QStringLiteral("color"), QStringLiteral("#34C759"));
        list.append(o);
    }

    for (int i = 0; i < m_waypoints.size(); ++i) {
        const QVariantMap wp = m_waypoints.at(i).toMap();
        QVariantMap m;
        m.insert(QStringLiteral("id"), QStringLiteral("wp%1").arg(i));
        m.insert(QStringLiteral("name"), QStringLiteral("途%1").arg(i + 1));
        m.insert(QStringLiteral("lat"), wp.value(QStringLiteral("lat")).toDouble());
        m.insert(QStringLiteral("lon"), wp.value(QStringLiteral("lon")).toDouble());
        m.insert(QStringLiteral("color"), QStringLiteral("#FF9500"));
        list.append(m);
    }

    if (m_hasDest) {
        QVariantMap pin;
        pin.insert(QStringLiteral("id"), QStringLiteral("destination"));
        pin.insert(QStringLiteral("name"), m_destName);
        pin.insert(QStringLiteral("lat"), m_destLat);
        pin.insert(QStringLiteral("lon"), m_destLon);
        pin.insert(QStringLiteral("color"), QStringLiteral("#FF3B30"));
        list.append(pin);
    }

    m_markers = list;
    emit markersChanged();
}

double MapTiles::wrapLon(double lon)
{
    lon = std::fmod(lon + 180.0, 360.0);
    if (lon < 0)
        lon += 360.0;
    return lon - 180.0;
}

double MapTiles::clampLat(double lat)
{
    return qBound(-85.05112878, lat, 85.05112878);
}
