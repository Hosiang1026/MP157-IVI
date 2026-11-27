#pragma once

#include <QObject>
#include <QPointF>
#include <QString>
#include <QVariantList>

class GpsSource;
class QNetworkAccessManager;

class MapTiles : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString tileRoot READ tileRoot NOTIFY tileRootChanged)
    Q_PROPERTY(QString tileSource READ tileSource NOTIFY tileSourceChanged)
    Q_PROPERTY(bool useRemote READ useRemote NOTIFY tileSourceChanged)
    Q_PROPERTY(int tileSize READ tileSize CONSTANT)
    Q_PROPERTY(int zoom READ zoom WRITE setZoom NOTIFY viewChanged)
    Q_PROPERTY(int minZoom READ minZoom NOTIFY zoomRangeChanged)
    Q_PROPERTY(int maxZoom READ maxZoom NOTIFY zoomRangeChanged)
    Q_PROPERTY(double centerLat READ centerLat NOTIFY viewChanged)
    Q_PROPERTY(double centerLon READ centerLon NOTIFY viewChanged)
    Q_PROPERTY(double vehicleLat READ vehicleLat NOTIFY vehicleChanged)
    Q_PROPERTY(double vehicleLon READ vehicleLon NOTIFY vehicleChanged)
    Q_PROPERTY(QVariantList markers READ markers NOTIFY markersChanged)
    Q_PROPERTY(QVariantList searchResults READ searchResults NOTIFY searchResultsChanged)
    Q_PROPERTY(bool searching READ searching NOTIFY searchingChanged)
    Q_PROPERTY(bool hasTiles READ hasTiles NOTIFY tileSourceChanged)
    Q_PROPERTY(QString originName READ originName NOTIFY originChanged)
    Q_PROPERTY(double originLat READ originLat NOTIFY originChanged)
    Q_PROPERTY(double originLon READ originLon NOTIFY originChanged)
    Q_PROPERTY(bool originIsCurrent READ originIsCurrent NOTIFY originChanged)
    Q_PROPERTY(QString destinationName READ destinationName NOTIFY destinationChanged)
    Q_PROPERTY(double destinationLat READ destinationLat NOTIFY destinationChanged)
    Q_PROPERTY(double destinationLon READ destinationLon NOTIFY destinationChanged)
    Q_PROPERTY(bool hasDestination READ hasDestination NOTIFY destinationChanged)
    Q_PROPERTY(QVariantList waypoints READ waypoints NOTIFY waypointsChanged)
    Q_PROPERTY(QString searchRole READ searchRole WRITE setSearchRole NOTIFY searchRoleChanged)
    Q_PROPERTY(bool canNavigate READ canNavigate NOTIFY destinationChanged)
    Q_PROPERTY(QString photonUrl READ photonUrl CONSTANT)
public:
    explicit MapTiles(QObject *parent = nullptr);

    QString tileRoot() const;
    QString tileSource() const;
    bool useRemote() const;
    int tileSize() const;
    int zoom() const;
    int minZoom() const;
    int maxZoom() const;
    double centerLat() const;
    double centerLon() const;
    double vehicleLat() const;
    double vehicleLon() const;
    QVariantList markers() const;
    QVariantList searchResults() const;
    bool searching() const;
    bool hasTiles() const;
    QString originName() const;
    double originLat() const;
    double originLon() const;
    bool originIsCurrent() const;
    QString destinationName() const;
    double destinationLat() const;
    double destinationLon() const;
    bool hasDestination() const;
    QVariantList waypoints() const;
    QString searchRole() const;
    bool canNavigate() const;
    QString photonUrl() const;

    void setGpsSource(GpsSource *gps);
    void setZoom(int z);
    void setSearchRole(const QString &role);

    Q_INVOKABLE void setCenter(double lat, double lon);
    Q_INVOKABLE void panByPixels(double dx, double dy);
    Q_INVOKABLE void zoomIn();
    Q_INVOKABLE void zoomOut();
    Q_INVOKABLE void centerOnVehicle();
    Q_INVOKABLE void setVehiclePosition(double lat, double lon);
    Q_INVOKABLE void searchPlaces(const QString &query);
    Q_INVOKABLE void clearSearch();
    Q_INVOKABLE void pickSearchResult(const QString &name, double lat, double lon);
    Q_INVOKABLE void setOriginCurrent();
    Q_INVOKABLE void setOriginPlace(const QString &name, double lat, double lon);
    Q_INVOKABLE void setDestinationPlace(const QString &name, double lat, double lon);
    Q_INVOKABLE void clearDestination();
    Q_INVOKABLE void addWaypoint(const QString &name, double lat, double lon);
    Q_INVOKABLE void removeWaypoint(int index);
    Q_INVOKABLE void clearWaypoints();
    Q_INVOKABLE void goToPlace(const QString &name, double lat, double lon);
    Q_INVOKABLE void stepTowardDestination(qreal factor = 0.08);
    Q_INVOKABLE void refreshTileSource();
    Q_INVOKABLE QString tileUrl(int z, int x, int y) const;
    Q_INVOKABLE bool tileExists(int z, int x, int y) const;
    Q_INVOKABLE QPointF latLonToWorld(double lat, double lon, int z) const;
    Q_INVOKABLE QPointF worldToLatLon(double wx, double wy, int z) const;
    Q_INVOKABLE qreal worldSize(int z) const;
    Q_INVOKABLE int tileCount(int z) const;

signals:
    void tileRootChanged();
    void tileSourceChanged();
    void viewChanged();
    void vehicleChanged();
    void markersChanged();
    void searchResultsChanged();
    void searchingChanged();
    void originChanged();
    void destinationChanged();
    void waypointsChanged();
    void searchRoleChanged();
    void zoomRangeChanged();

private:
    QString detectTileRoot() const;
    QString tileFilePath(int z, int x, int y) const;
    QString formatTemplate(const QString &tmpl, int z, int x, int y) const;
    void rebuildMarkers();
    void setSearching(bool on);
    void probeRemote();
    void syncFromGps();
    void searchPhoton(const QString &query);
    void searchOpenMeteo(const QString &query);
    void applySearchResults(const QVariantList &results);
    static double wrapLon(double lon);
    static double clampLat(double lat);
    static QString envOr(const char *key, const QString &fallback);
    static QString resolveTileTemplate();
    static QString resolvePhotonUrl();

    GpsSource *m_gps = nullptr;
    QNetworkAccessManager *m_net = nullptr;
    QString m_tileRoot;
    QString m_remoteTemplate;
    QString m_photonUrl;
    bool m_useRemote = false;
    bool m_hasLocal = false;
    int m_zoom = 15;
    int m_minZoom = 12;
    int m_maxZoom = 16;
    double m_centerLat = 30.2630;
    double m_centerLon = 120.1425;
    double m_vehicleLat = 30.2630;
    double m_vehicleLon = 120.1425;
    bool m_originIsCurrent = true;
    QString m_originName = QStringLiteral("当前位置");
    double m_originLat = 30.2630;
    double m_originLon = 120.1425;
    QString m_destName;
    double m_destLat = 0;
    double m_destLon = 0;
    bool m_hasDest = false;
    QVariantList m_waypoints;
    QString m_searchRole = QStringLiteral("destination");
    QVariantList m_markers;
    QVariantList m_searchResults;
    bool m_searching = false;
};
