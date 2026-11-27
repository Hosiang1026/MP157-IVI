#include "LocalAudioBackend.hpp"

#include <QByteArray>
#include <QFile>
#include <QtEndian>
#include <QtGlobal>
#include <QtMath>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <mmsystem.h>
#elif defined(IVI_HAVE_ALSA)
#include <alsa/asoundlib.h>
#endif

struct LocalAudioBackend::Impl {
#ifdef Q_OS_WIN
    void mci(const QString &command)
    {
        mciSendStringW(reinterpret_cast<const wchar_t *>(command.utf16()), nullptr, 0, nullptr);
    }
    QString mciStatus(const wchar_t *command)
    {
        wchar_t buffer[64] = {};
        mciSendStringW(command, buffer, 64, nullptr);
        return QString::fromWCharArray(buffer);
    }
#elif defined(IVI_HAVE_ALSA)
    snd_pcm_t *pcm = nullptr;
    QByteArray data;
    int rate = 44100;
    int channels = 2;
    int offset = 0;
    qreal volume = 1.0;

    void closeDevice()
    {
        if (!pcm)
            return;
        snd_pcm_drop(pcm);
        snd_pcm_close(pcm);
        pcm = nullptr;
    }

    void clear()
    {
        closeDevice();
        data.clear();
        offset = 0;
    }

    bool loadWav(const QString &path)
    {
        clear();
        QFile file(path);
        if (!file.open(QIODevice::ReadOnly))
            return false;
        const QByteArray all = file.readAll();
        if (all.size() < 44)
            return false;
        int bits = 16;
        int dataSize = 0;
        int dataPos = -1;
        int i = 12;
        while (i + 8 <= all.size()) {
            const QByteArray id = all.mid(i, 4);
            const quint32 size =
                qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(all.constData() + i + 4));
            if (id == "fmt " && i + 24 <= all.size()) {
                channels = qFromLittleEndian<quint16>(reinterpret_cast<const uchar *>(all.constData() + i + 10));
                rate = int(qFromLittleEndian<quint32>(reinterpret_cast<const uchar *>(all.constData() + i + 12)));
                bits = qFromLittleEndian<quint16>(reinterpret_cast<const uchar *>(all.constData() + i + 22));
            } else if (id == "data") {
                dataPos = i + 8;
                dataSize = int(size);
                break;
            }
            i += 8 + int(size) + int(size & 1);
        }
        if (dataPos < 0 || bits != 16 || channels <= 0 || rate <= 0)
            return false;
        data = all.mid(dataPos, qMin(dataSize, all.size() - dataPos));
        offset = 0;
        const QByteArray alsaDev = qgetenv("IVI_ALSA_DEVICE");
        const char *devName = alsaDev.isEmpty() ? "default" : alsaDev.constData();
        if (snd_pcm_open(&pcm, devName, SND_PCM_STREAM_PLAYBACK, 0) < 0) {
            pcm = nullptr;
            return false;
        }
        if (snd_pcm_set_params(pcm, SND_PCM_FORMAT_S16_LE, SND_PCM_ACCESS_RW_INTERLEAVED, unsigned(channels),
                               unsigned(rate), 1, 100000)
            < 0) {
            closeDevice();
            return false;
        }
        return true;
    }

    void seekMs(int ms)
    {
        const int frameBytes = qMax(1, channels) * 2;
        const qint64 byte = qint64(ms) * rate * frameBytes / 1000;
        offset = int(qBound(qint64(0), byte - (byte % frameBytes), qint64(data.size())));
        if (pcm)
            snd_pcm_drop(pcm), snd_pcm_prepare(pcm);
    }

    void writeMs(int ms)
    {
        if (!pcm || data.isEmpty() || offset >= data.size())
            return;
        const int frameBytes = qMax(1, channels) * 2;
        int bytes = rate * frameBytes * ms / 1000;
        bytes -= bytes % frameBytes;
        bytes = qMin(bytes, data.size() - offset);
        if (bytes <= 0)
            return;
        QByteArray chunk = data.mid(offset, bytes);
        if (volume < 0.999) {
            auto *s = reinterpret_cast<qint16 *>(chunk.data());
            const int n = chunk.size() / 2;
            for (int i = 0; i < n; ++i)
                s[i] = qint16(qBound(-32768, int(s[i] * volume), 32767));
        }
        const char *p = chunk.constData();
        snd_pcm_uframes_t left = snd_pcm_uframes_t(bytes / frameBytes);
        while (left > 0) {
            const snd_pcm_sframes_t n = snd_pcm_writei(pcm, p, left);
            if (n == -EPIPE) {
                snd_pcm_prepare(pcm);
                continue;
            }
            if (n < 0)
                break;
            p += n * frameBytes;
            left -= snd_pcm_uframes_t(n);
        }
        offset += bytes;
    }
#endif
};

LocalAudioBackend::LocalAudioBackend()
    : m(new Impl)
{
}

LocalAudioBackend::~LocalAudioBackend()
{
    close();
    delete m;
    m = nullptr;
}

void LocalAudioBackend::close()
{
#ifdef Q_OS_WIN
    m->mci(QStringLiteral("close iviMusic"));
#elif defined(IVI_HAVE_ALSA)
    m->clear();
#endif
}

bool LocalAudioBackend::openWav(const QString &path)
{
#ifdef Q_OS_WIN
    m->mci(QStringLiteral("close iviMusic"));
    if (path.isEmpty())
        return false;
    m->mci(QStringLiteral("open \"%1\" type waveaudio alias iviMusic").arg(path));
    return true;
#elif defined(IVI_HAVE_ALSA)
    return m->loadWav(path);
#else
    Q_UNUSED(path);
    return false;
#endif
}

void LocalAudioBackend::play()
{
#ifdef Q_OS_WIN
    m->mci(QStringLiteral("play iviMusic"));
#endif
}

void LocalAudioBackend::pause()
{
#ifdef Q_OS_WIN
    m->mci(QStringLiteral("pause iviMusic"));
#elif defined(IVI_HAVE_ALSA)
    if (m->pcm)
        snd_pcm_drop(m->pcm), snd_pcm_prepare(m->pcm);
#endif
}

void LocalAudioBackend::seekMs(int ms)
{
#ifdef Q_OS_WIN
    m->mci(QStringLiteral("seek iviMusic to %1").arg(ms));
#elif defined(IVI_HAVE_ALSA)
    m->seekMs(ms);
#else
    Q_UNUSED(ms);
#endif
}

void LocalAudioBackend::setVolume(qreal linear01)
{
#ifdef Q_OS_WIN
    const int volume = qBound(0, qRound(linear01 * 1000.0), 1000);
    m->mci(QStringLiteral("setaudio iviMusic volume to %1").arg(volume));
#elif defined(IVI_HAVE_ALSA)
    m->volume = linear01;
#else
    Q_UNUSED(linear01);
#endif
}

void LocalAudioBackend::writeChunkMs(int ms)
{
#ifdef Q_OS_WIN
    Q_UNUSED(ms);
#elif defined(IVI_HAVE_ALSA)
    m->writeMs(ms);
#else
    Q_UNUSED(ms);
#endif
}

bool LocalAudioBackend::ended() const
{
#ifdef Q_OS_WIN
    const int ms = m->mciStatus(L"status iviMusic position").toInt();
    const int length = m->mciStatus(L"status iviMusic length").toInt();
    return m->mciStatus(L"status iviMusic mode") == QStringLiteral("stopped") && length > 0 && ms + 400 >= length;
#elif defined(IVI_HAVE_ALSA)
    return !m->data.isEmpty() && m->offset >= m->data.size();
#else
    return false;
#endif
}

int LocalAudioBackend::positionSec() const
{
#ifdef Q_OS_WIN
    return m->mciStatus(L"status iviMusic position").toInt() / 1000;
#elif defined(IVI_HAVE_ALSA)
    return 0;
#else
    return 0;
#endif
}
