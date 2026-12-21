#include "Core.h"

/* One serial consumer. At the fastest menu interval (2 s) this holds >5 min. */
static PulseSample ring[320];
static int count, cursor;
static double lastLimit;
void pulseClear(void) { count = cursor = 0; lastLimit = NAN; }

PulseTrend pulseTrack(PulseSample x) {
    PulseTrend r = {0, NAN, NAN, NAN, NAN, PulseUnknown, 0};
    if (count) {
        PulseSample last = ring[(cursor+319)%320];
        double dt = x.timestamp - last.timestamp;
        if (dt <= 0 || dt > 25 || last.external != x.external ||
            (isfinite(x.limitW) && isfinite(lastLimit) && fabs(x.limitW-lastLimit)>1.0)) {
            pulseClear();
        }
    }
    if (!count) r.restarted = 1;
    if (isfinite(x.limitW)) lastLimit = x.limitW;
    ring[cursor] = x;
    cursor = (cursor+1)%320;
    if (count<320) count++;
    double load=0, input=0, battery=0, tLoad=0, tInput=0, tBat=0, tNegative=0;
    for (int j=0; j<count; ++j) {
        PulseSample p=ring[(cursor+319-j)%320];
        if (x.timestamp-p.timestamp > 300.0) break;
        r.elapsed = x.timestamp-p.timestamp;
        if (isfinite(p.loadW)) r.peakLoad = fmax(r.peakLoad, p.loadW);
        if (!j) continue;
        double dt=ring[(cursor+320-j)%320].timestamp - p.timestamp;
        if (isfinite(p.loadW)) { load+=p.loadW*dt; tLoad+=dt; }
        if (isfinite(p.inputW)) { input+=p.inputW*dt; tInput+=dt; }
        if (isfinite(p.batteryW)) {
            battery+=p.batteryW*dt; tBat+=dt;
            if (p.batteryW < -0.5) tNegative+=dt;
        }
    }
    if (tLoad) r.meanLoad=load/tLoad;
    if (tInput) r.meanInput=input/tInput;
    if (tBat) r.meanBattery=battery/tBat;
    /* Charging the battery is flexible demand, separate from work. */
    double inputForWork=r.meanInput - fmax(0, r.meanBattery);
    int near = isfinite(x.limitW) && x.limitW > 0 &&
        ((tInput>=r.elapsed*0.75 && inputForWork>=0.85*x.limitW) ||
         (tLoad>=r.elapsed*0.75 && r.meanLoad>=0.90*x.limitW));
    if (x.external<0) r.state=PulseUnknown;
    else if (!x.external) r.state=PulseUnplugged;
    else if (r.elapsed<180) r.state=PulseCollecting;
    else if (!isfinite(x.batteryW) || tBat<r.elapsed*0.75) r.state=PulseNoFlow;
    else if (r.meanBattery < -1.0 && tNegative/tBat>=0.60) r.state=near?PulseShort:PulseDraw;
    else if (r.meanBattery < -1.0) r.state=PulseDraw;
    else r.state=near?PulseTight:PulseOkay;
    return r;
}
