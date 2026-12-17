#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

// One finger in a trackpad frame, as laid out by Apple's private MultitouchSupport framework.
// Apple does not document this. The layout was checked against live data on macOS 27.0 (M1 Max).
typedef struct {
    int32_t frame;
    double timestamp;     // seconds
    int32_t identifier;   // stable while the finger stays down
    int32_t state;        // 3 = landing, 4 = touching, 5 and up = leaving
    int32_t fingerID;
    int32_t handID;
    float normalizedX, normalizedY;
    float velocityX, velocityY;
    float size;           // contact area, arbitrary units, steps of 1/256
    float force;          // grams, whole numbers
    float angle;
    float majorAxis, minorAxis;
    float xMillimeters, yMillimeters;
    float velocityXMillimeters, velocityYMillimeters;
    int32_t unknown1, unknown2;
    float density;
} MTContact;

_Static_assert(sizeof(MTContact) == 96, "MTContact must match the framework's 96-byte stride");
_Static_assert(offsetof(MTContact, size) == 48, "unexpected MTContact layout");
_Static_assert(offsetof(MTContact, force) == 52, "unexpected MTContact layout");
_Static_assert(offsetof(MTContact, xMillimeters) == 68, "unexpected MTContact layout");

typedef enum {
    MTStartOK = 0,
    MTStartFrameworkUnavailable,
    MTStartNoForceTrackpad,
    MTStartFailed,
} MTStartResult;

// Called on a framework-owned thread, about 125 times a second while a finger is down.
typedef void (*MTFrameHandler)(const MTContact *contacts, int32_t count, double timestamp);

MTStartResult MTReaderStart(MTFrameHandler handler);
void MTReaderStop(void);

#endif
