#ifndef PULSO_EXTRAS_H
#define PULSO_EXTRAS_H
#include <stdint.h>

/* Poll on one serial queue. Borrowed app names last until the next poll. */
typedef struct {
    const char *label;
    double cpu, watts, memory, seconds;
    int awake, count;
} PulseProcess;
typedef struct {
    double gpu, efficiency, performance, mhzE, mhzP, mhzGPU;
    double fan0, fan1, compressed, swap, diskRead, diskWrite, down, up;
    double health, cycles, ownCPU, ownMiB;
    int pressure;
    int chip, coresE, coresP, coresS, verified;
    double superUsage;
} PulseHardware;
typedef struct { double measured, wh, demand, remaining, finishWh, hours; } PulsePlan;
int pulsoApps(double now);
PulseProcess pulsoProcess(int index);
void pulsoAppsReset(void);
PulseHardware pulsoHardware(double now, int frequencies);
void pulsoHardwareReset(void);
int pulsoChipID(void);
double pulsoFan(int number, double now);
void pulsoHealth(double *percent, double *cycles);
void pulsoClocks(PulseHardware *metrics, int active);
void pulsoGPUClockDiagnostic(void);
PulsePlan pulsoForecast(double seconds,double wh,double load,double powerIn,double targetHours,
                         double capacity,double percent,double efficiency,double others);
double pulsoDelta(double oldTime,double now);
#endif
