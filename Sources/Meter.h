#ifndef PULSO_METER_H
#define PULSO_METER_H
#include <stdint.h>
#include "Extras.h"

/* Missing readings use NaN. External power: 1 yes, 0 no, -1 unknown.
   batteryW is positive into the pack, negative out of it. */
typedef struct {
    double timestamp, loadW, inputW, limitW, batteryW, percent;
    double cpu, ramGiB, totalGiB, cpuC, cpuHotC, gpuC, batteryC;
    int cpuFromDie, peakFromDie;
    int external, fastLoad, fastInput, fastBattery;
    int chip, hasBattery;
} PulseSample;

typedef enum {
    PulseUnknown, PulseUnplugged, PulseCollecting, PulseOkay, PulseTight,
    PulseDraw, PulseShort, PulseNoFlow
} PulseCondition;

typedef struct {
    double elapsed, meanLoad, peakLoad, meanBattery, meanInput;
    int state, restarted;
} PulseTrend;

PulseSample pulseRead(void);
void pulseClose(void);
PulseTrend pulseTrack(PulseSample point);
void pulseClear(void);
#endif
