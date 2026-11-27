#ifndef DBUS_ARCH_DEPS_H
#define DBUS_ARCH_DEPS_H

#include <stdint.h>

#define DBUS_HAVE_INT64 1
typedef long long dbus_int64_t;
typedef unsigned long long dbus_uint64_t;
#define DBUS_INT64_CONSTANT(val) (val##LL)
#define DBUS_UINT64_CONSTANT(val) (val##ULL)

typedef short dbus_int16_t;
typedef unsigned short dbus_uint16_t;
typedef int dbus_int32_t;
typedef unsigned int dbus_uint32_t;

#endif
