#include "Core.h"
#include <stdio.h>
#include <stdlib.h>
static int checked;
#define CHECK(x) do { ++checked; if (!(x)) { fprintf(stderr, "Prueba fallida, línea %d: %s\n",__LINE__,#x); exit(1); } } while (0)
#define CLOSE(a,b) (fabs((a)-(b))<0.00001)

static PulseSample point(double time, double load, double input, double net) {
    return (PulseSample){ .timestamp=time,.loadW=load,.inputW=input,.batteryW=net,.external=1,.limitW=60 };
}
static PulseTrend window(double load,double input,double net) {
    pulseClear();
    PulseTrend t={0};
    for (int sec=0;sec<=300;sec+=2) t=pulseTrack(point(sec,load,input,net));
    return t;
}
int main(void) {
    double idle[]={6.7,7,4.633,8.425,-4,0,2.2,NAN}, hottest=NAN;
    CHECK(isnan(thermalMean(idle,8,&hottest)) && isnan(hottest));
    double mixed[]={7,48,50,6.7,46,130,NAN};
    CHECK(CLOSE(thermalMean(mixed,7,&hottest),48));
    CHECK(CLOSE(hottest,50));
    CHECK(CLOSE(thermalMean((double[]){8.425,47.2},2,NULL),47.2));
    CHECK(isnan(dieC(14.99)) && isnan(dieC(125.1)));
    CHECK(CLOSE(dieC(15),15) && CLOSE(dieC(125),125));
    CHECK(isnan(packC(INT64_MIN)) && isnan(packC(0)) && isnan(packC(9999)));
    CHECK(CLOSE(packC(3079),30.79));
    CHECK(CLOSE(fromMW(19100),19.1));
    CHECK(isnan(fromMW(-1)));
    CHECK(isnan(fromMW(9000000000.0)));
    CHECK(currentMA(65535)==-1);
    CHECK(currentMA(4294966996LL)==-300);
    CHECK(currentMA(-800)==-800);
    CHECK(isnan(currentMA(INT64_MIN)));
    CHECK(CLOSE(batteryWatts(12000,-500),-6));
    CHECK(CLOSE(batteryWatts(12000,3000),36));
    CHECK(isnan(batteryWatts(-1,50)));
    CHECK(CLOSE(usedGiB(65536,32768,65536,65536,16384,32),2.5));
    uint32_t p[4]={0}, n[4]={10,9,1,80};
    CHECK(CLOSE(cpuPercent(n,p),20));
    CHECK(isnan(cpuPercent(p,p)));
    p[0]=UINT32_MAX-9; n[0]=0;
    CHECK(CLOSE(cpuPercent(n,p),20));
    uint8_t be[]={0x2e,0xe0}, le[]={0xe0,0x2e}, a[]={0xfe,0x0c}, rev[]={0x0c,0xfe};
    CHECK(CLOSE(packSMC(be,a,12030),-6));
    CHECK(CLOSE(packSMC(le,rev,12020),-6));
    CHECK(isnan(packSMC(be,a,17899)));
    CHECK(isnan(packSMC(be,a,NAN)));
    float raw=19.1f;
    CHECK(CLOSE(decodeScalar(code4("flt "),4,(const uint8_t *)&raw),19.1));
    CHECK(isnan(decodeScalar(code4("flt "),2,be)));
    CHECK(CLOSE(decodeScalar(code4("sp78"),2,(const uint8_t[]){20,128}),20.5));
    CHECK(isnan(decodeScalar(code4("zzzz"),2,be)));
    PulseTrend t=window(19.1,19.4,0);
    CHECK(t.state==PulseOkay);
    CHECK(CLOSE(t.elapsed,300) && CLOSE(t.meanLoad,19.1) && CLOSE(t.peakLoad,19.1));
    CHECK(CLOSE(t.meanBattery,0) && CLOSE(t.meanInput,19.4));
    CHECK(window(19.1,53,30).state==PulseOkay);
    CHECK(window(54,55,0).state==PulseTight);
    CHECK(window(19.1,58,38.9).state==PulseOkay);
    CHECK(window(56,58,2).state==PulseTight);
    CHECK(window(72,59,-13).state==PulseShort);
    CHECK(window(20,17,-3).state==PulseDraw);
    CHECK(window(NAN,NAN,NAN).state==PulseNoFlow);
    CHECK(window(NAN,53,NAN).state==PulseNoFlow);
    CHECK(window(22,34,10).state==PulseOkay);
    pulseClear();
    for (int i=0;i<=600;i+=2) t=pulseTrack(i==250?point(i,90,59,-31):point(i,19.1,19.4,0));
    CHECK(CLOSE(t.elapsed,300) && CLOSE(t.peakLoad,19.1));
    t=pulseTrack(point(602,85,59,-26));
    CHECK(t.state==PulseOkay && CLOSE(t.peakLoad,85));
    PulseSample different=point(604,21,22,0);
    different.limitW=100;
    t=pulseTrack(different);
    CHECK(t.state==PulseCollecting && t.restarted && t.elapsed==0);
    different.external=0; different.timestamp=606;
    t=pulseTrack(different);
    CHECK(t.state==PulseUnplugged && t.restarted);
    different.external=-1; different.timestamp=608;
    CHECK(pulseTrack(different).state==PulseUnknown);
    (void)window(90,60,-30);
    CHECK(pulseTrack(point(600,20,20,0)).state==PulseCollecting);
    pulseClear();
    for(int i=0;i<100;i+=2) t=pulseTrack(point(i,20,20,0));
    for(int i=100;i<=200;i+=10) t=pulseTrack(point(i,40,40,0));
    CHECK(CLOSE(t.meanLoad,30));
    CHECK(t.state==PulseOkay);
    printf("Pulso · %d comprobaciones superadas\n",checked);
    return 0;
}
