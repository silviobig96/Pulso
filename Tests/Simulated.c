#define PULSO_TEST_HOST 1
#include "Sensors.c"
int main(void){
 PulseSample s=pulseRead();
 assert(isnan(s.cpu)&&s.ramGiB==3&&s.totalGiB==32);
 s=pulseRead();
 assert(s.external==1&&s.percent==100&&s.limitW==60&&s.cpu==20);
 assert(s.fastLoad&&s.fastInput&&s.fastBattery);
 assert(s.loadW==29.25&&s.inputW==17.25&&s.batteryW== -12&&s.cpuC==50);
 pulseClose();
 mode=1;
 s=pulseRead();
 assert(!s.fastLoad&&!s.fastInput&&!s.fastBattery);
 assert(s.loadW==19.1&&s.inputW==20&&s.batteryW== -6&&isnan(s.cpuC));
 assert(s.limitW==60&&s.percent==100&&isnan(s.cpu));
 mode=2;
 s=pulseRead();
 assert(s.external==0 && isnan(s.inputW)&&isnan(s.limitW));
 pulseClose();
 mode=3;
 s=pulseRead();
 assert(s.external== -1&&isnan(s.loadW)&&isnan(s.percent)&&isnan(s.batteryW));
 pulseClose();
 mode=4; s=pulseRead();
 assert(isnan(s.cpuC) && isnan(s.cpuHotC) && isnan(s.gpuC));
 assert(fabs(s.batteryC-30.79)<1e-6);
 pulseClose();
 mode=5; s=pulseRead();
 assert(s.cpuC==45 && s.cpuHotC==48 && s.gpuC==40 && !s.cpuFromDie && !s.peakFromDie);
 pulseClose();
 mode=6; s=pulseRead();
 assert(s.cpuC==60 && s.cpuHotC==75 && s.cpuFromDie && s.peakFromDie && isnan(s.gpuC));
 pulseClose();
 double health,cycles;
 mode=7; pulsoHealth(&health,&cycles);
 assert(health==91 && cycles==161);
 mode=8; pulsoHealth(&health,&cycles);
 assert(health==89.5 && cycles==161);
 mode=9; pulseRead(); pulsoHealth(&health,&cycles);
 assert(health==91 && cycles==161);
 pulseClose();
 mode=0; pulsoHealth(&health,&cycles);
 assert(isnan(health) && isnan(cycles));
 pulseClose();
 puts("Sensores · 11 escenarios simulados superados");
}
