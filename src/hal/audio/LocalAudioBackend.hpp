#pragma once

#include <QString>

class LocalAudioBackend {
public:
    LocalAudioBackend();
    ~LocalAudioBackend();

    void close();
    bool openWav(const QString &path);
    void play();
    void pause();
    void seekMs(int ms);
    void setVolume(qreal linear01);
    void writeChunkMs(int ms);
    bool ended() const;
    int positionSec() const;

private:
    struct Impl;
    Impl *m = nullptr;
};
