#include "LinuxAlsaVolume.hpp"

#include <QByteArray>
#include <QtMath>

#if defined(IVI_HAVE_ALSA)
#include <alsa/asoundlib.h>
#endif

namespace LinuxAlsaVolume {
namespace {

QByteArray controlName()
{
    const QByteArray env = qgetenv("IVI_ALSA_VOLUME_CONTROL");
    return env.isEmpty() ? QByteArray("Speaker") : env;
}

} // namespace

bool apply(qreal linear01)
{
#if defined(IVI_HAVE_ALSA)
    snd_mixer_t *mixer = nullptr;
    if (snd_mixer_open(&mixer, 0) < 0)
        return false;
    if (snd_mixer_attach(mixer, "default") < 0
        || snd_mixer_selem_register(mixer, nullptr, nullptr) < 0
        || snd_mixer_load(mixer) < 0) {
        snd_mixer_close(mixer);
        return false;
    }
    snd_mixer_selem_id_t *sid = nullptr;
    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, controlName().constData());
    snd_mixer_elem_t *elem = snd_mixer_find_selem(mixer, sid);
    if (!elem) {
        snd_mixer_close(mixer);
        return false;
    }
    long minV = 0;
    long maxV = 0;
    if (snd_mixer_selem_get_playback_volume_range(elem, &minV, &maxV) < 0 || maxV <= minV) {
        snd_mixer_close(mixer);
        return false;
    }
    const long value = minV + long(qRound(qBound(0.0, linear01, 1.0) * double(maxV - minV)));
    snd_mixer_selem_set_playback_volume_all(elem, value);
    snd_mixer_close(mixer);
    return true;
#else
    Q_UNUSED(linear01);
    return false;
#endif
}

qreal read()
{
#if defined(IVI_HAVE_ALSA)
    snd_mixer_t *mixer = nullptr;
    if (snd_mixer_open(&mixer, 0) < 0)
        return -1;
    if (snd_mixer_attach(mixer, "default") < 0
        || snd_mixer_selem_register(mixer, nullptr, nullptr) < 0
        || snd_mixer_load(mixer) < 0) {
        snd_mixer_close(mixer);
        return -1;
    }
    snd_mixer_selem_id_t *sid = nullptr;
    snd_mixer_selem_id_alloca(&sid);
    snd_mixer_selem_id_set_index(sid, 0);
    snd_mixer_selem_id_set_name(sid, controlName().constData());
    snd_mixer_elem_t *elem = snd_mixer_find_selem(mixer, sid);
    if (!elem) {
        snd_mixer_close(mixer);
        return -1;
    }
    long minV = 0;
    long maxV = 0;
    long cur = 0;
    if (snd_mixer_selem_get_playback_volume_range(elem, &minV, &maxV) < 0 || maxV <= minV) {
        snd_mixer_close(mixer);
        return -1;
    }
    if (snd_mixer_selem_get_playback_volume(elem, SND_MIXER_SCHN_FRONT_LEFT, &cur) < 0) {
        snd_mixer_close(mixer);
        return -1;
    }
    snd_mixer_close(mixer);
    return qreal(cur - minV) / qreal(maxV - minV);
#else
    return -1;
#endif
}

} // namespace LinuxAlsaVolume
