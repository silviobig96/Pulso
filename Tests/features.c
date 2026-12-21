#include "Meter.h"
/* Check the same header imported by Swift without linking macOS frameworks. */
_Static_assert(_Generic(&pulsoGPUClockDiagnostic, void (*)(void): 1, default: 0),
               "The GPU diagnostic must be declared for Swift in Meter.h or Extras.h");

#include "Usage.h"
#include <stdio.h>
#include <assert.h>
int main(void) {
    char label[10];
    copyLabel(label,sizeof label,"/Applications/Code.app/Contents/Helpers/Helper.app/Contents/MacOS/Helper","Helper");
    assert(!strcmp(label,"Code"));
    copyLabel(label,sizeof label,"/usr/bin/bash","sh\nell");
    assert(!strcmp(label,"sh ell"));
    copyLabel(label,sizeof label,NULL,"1234567890123");
    assert(!strcmp(label,"123456789"));
    ProcessCounter a={.pid=12,.birth=111,.cpuTicks=100,.wallTicks=10,.bytes=8388608,
        .label="Pulso",.energyAvailable=1},b=a;
    b.wallTicks+=1000; b.cpuTicks+=3000; b.nanojoules=3000000000ULL;
    PulseProcess r=measureProcess(&b,&a,2,12);
    assert(r.cpu==25 && r.memory==8 && r.watts==1.5 && r.seconds==2);
    assert(isnan(measureProcess(&b,NULL,2,12).watts));
    assert(isnan(measureProcess(&b,&a,50,12).watts));
    b.birth++; assert(isnan(measureProcess(&b,&a,2,12).cpu));
    b.birth--; b.energyAvailable=0;
    assert(isnan(measureProcess(&b,&a,2,12).watts));
    b.energyAvailable=1; a.nanojoules=b.nanojoules+1;
    assert(isnan(measureProcess(&b,&a,2,12).watts));
    b.cpuTicks=1; assert(isnan(measureProcess(&b,&a,2,12).cpu));
    assert(isnan(ratioPct(5,0,1)) && isnan(ratioPct(1000,1,1)));
    assert(ratioPct(12,12,1)==100);
    assert(isnan(ratioPct(5,100,0)));
    assert(rateMB(10000100,100,2)==5 && isnan(rateMB(10,100,2)));
    assert(isnan(rateMB(1,0,26)) && isnan(rateMB(1,NAN,1)));
    assert(pulsoDelta(11,13)==2 && !pulsoDelta(12,11) && !pulsoDelta(1,120));
    PulsePlan p=pulsoForecast(3600,20,20,22,8,1024,50,80,10);
    assert(p.demand==40 && p.remaining==512 && p.finishWh==280 && p.hours==12.8);
    p=pulsoForecast(28800,160,20,NAN,8,1024,0,100,0);
    assert(p.finishWh==0 && p.demand==20 && p.hours==0);
    assert(pulsoForecast(0,0,80,60,8,1024,100,100,0).finishWh==640);
    assert(isnan(pulsoForecast(0,0,20,10,8,1024,100,0,10).hours));
    assert(isnan(pulsoForecast(0,0,NAN,10,8,1024,100,90,10).hours));
    puts("Procesos, tasas y jornada · 19 comprobaciones superadas");
}
