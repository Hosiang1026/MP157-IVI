#ifndef EGLVIVANTE_H
#define EGLVIVANTE_H

#include <EGL/egl.h>

#ifdef __cplusplus
extern "C" {
#endif

EGLNativeDisplayType fbGetDisplayByIndex(int displayIndex);
void fbGetDisplayGeometry(EGLNativeDisplayType display, int *width, int *height);
EGLNativeWindowType fbCreateWindow(EGLNativeDisplayType display, int x, int y, int width, int height);
void fbDestroyWindow(EGLNativeWindowType window);

#ifdef __cplusplus
}
#endif

#endif
