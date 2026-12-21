#include "Extras.h"
#include <math.h>

/* Keep sleep and missed samples out of both the average and Wh totals. */
double pulsoDelta(double oldTime,double now) {
    double dt=now-oldTime;
    return isfinite(dt) && dt>0 && dt<=25 ? dt : 0;
}
PulsePlan pulsoForecast(double seconds,double wh,double load,double powerIn,double targetHours,
                         double capacity,double percent,double efficiency,double others) {
    PulsePlan p={seconds,wh,NAN,NAN,NAN,NAN};
    if (!(load>0 && load<=500 && efficiency>0 && efficiency<=100 &&
          percent>=0 && percent<=100 && capacity>0 && others>=0 && targetHours>=0)) return p;
    /* Use at least the Mac's own load. Include ongoing battery charging if visible.
       "others" is entered as additional load at the outputs of the station. */
    const double outW=fmax(load, powerIn>0 && powerIn<=500 ? powerIn : load)+others;
    p.demand=outW/(efficiency/100.0);
    p.remaining=capacity*percent/100.0;
    p.hours=p.remaining/p.demand;
    p.finishWh=p.demand*fmax(0,targetHours-seconds/3600.0);
    return p;
}
