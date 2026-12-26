#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdint.h>

// Layout eines Fingerkontakts, wie ihn MultitouchSupport.framework liefert.
// Apple dokumentiert das nicht; die Felder stammen aus Community-Analysen.
typedef struct {
    float x;
    float y;
} BTVector;

typedef struct {
    BTVector position;
    BTVector velocity;
} BTReadout;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state; // 1-3: Annäherung, 4: Aufsetzen, 5: Berührung, 6-7: Abheben
    int32_t fingerID;
    int32_t handID;
    BTReadout normalized; // 0...1, Ursprung unten links
    float total;
    float pressure; // Gramm, nur mit Force Touch
    float angle;
    float majorAxis; // mm
    float minorAxis; // mm
    BTReadout absolute; // mm
    int32_t unknown2;
    int32_t unknown3;
    float density;
} BTContact;

_Static_assert(sizeof(BTContact) == 96, "Unerwartetes Layout von BTContact");

typedef void (*BTContactCallback)(void *device, const BTContact *contacts,
                                  int32_t count, double timestamp, int32_t frame);

#endif
