#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>

class WallpaperStore : public QObject {
    Q_OBJECT
    Q_PROPERTY(QString current READ current NOTIFY currentChanged)
    Q_PROPERTY(QVariantList items READ items NOTIFY itemsChanged)
    Q_PROPERTY(int customCount READ customCount NOTIFY itemsChanged)
    Q_PROPERTY(bool darkBackdrop READ darkBackdrop NOTIFY darkBackdropChanged)
public:
    static constexpr int kMaxCustom = 5;

    explicit WallpaperStore(QObject *parent = nullptr);

    QString current() const;
    QVariantList items() const;
    int customCount() const;
    bool darkBackdrop() const;

    Q_INVOKABLE void select(const QString &path);
    Q_INVOKABLE QVariantList pickableImages() const;
    Q_INVOKABLE bool importFrom(const QString &path);
    Q_INVOKABLE bool removeCustom(const QString &path);

signals:
    void currentChanged();
    void itemsChanged();
    void darkBackdropChanged();

private:
    void reload();
    void setCurrent(const QString &filePath);
    bool copyIn(const QString &sourcePath);
    void refreshBackdrop();
    static bool imageIsDark(const QString &filePath);
    QString picturesDir() const;

    QString m_builtinDir;
    QString m_userDir;
    QString m_current;
    QVariantList m_items;
    bool m_darkBackdrop = true;
};
