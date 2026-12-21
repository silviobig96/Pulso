#ifndef PULSO_USAGE_H
#define PULSO_USAGE_H
#include "Extras.h"
#include <math.h>
#include <string.h>
#include <stdlib.h>

typedef struct {
    int pid;
    uint64_t birth, cpuTicks, wallTicks, nanojoules, bytes;
    char label[112];
    int energyAvailable;
} ProcessCounter;

static inline int orderPID(const void *a,const void *b) {
    int x=((const ProcessCounter*)a)->pid, y=((const ProcessCounter*)b)->pid;
    return (x>y)-(x<y);
}
static inline double ratioPct(uint64_t diff,uint64_t ticks,int cores) {
    if (!ticks || cores<1) return NAN;
    double n=100.0*((double)diff/ticks)/cores;
    return n>=0 && n<=101 ? fmin(n,100) : NAN;
}
static inline PulseProcess measureProcess(const ProcessCounter *now,const ProcessCounter *old,
                                          double dt,int cores) {
    PulseProcess v={.label=now->label,.cpu=NAN,.watts=NAN,.memory=now->bytes/1048576.0,.count=1};
    if (!old || old->pid!=now->pid || old->birth!=now->birth ||
        now->wallTicks<=old->wallTicks || dt<0.25 || dt>45 ||
        strcmp(old->label,now->label)) return v;
    if (now->cpuTicks>=old->cpuTicks)
        v.cpu=ratioPct(now->cpuTicks-old->cpuTicks,now->wallTicks-old->wallTicks,cores);
    if (now->energyAvailable && old->energyAvailable && now->nanojoules>=old->nanojoules) {
        double w=(now->nanojoules-old->nanojoules)/1e9/dt;
        if (w<=500) { v.watts=w; v.seconds=dt; }
    }
    return v;
}
static inline double rateMB(double current,double previous,double dt) {
    return isfinite(previous) && current>=previous && dt>=0.25 && dt<=25
         ? (current-previous)/1e6/dt : NAN;
}
static inline void copyLabel(char *out,size_t size,const char *path,const char *fallback) {
    const char *end=path ? strstr(path,".app/") : NULL;
    const char *start=end;
    if (end) while(start>path && start[-1]!='/') --start;
    if (!end || start==end) { start=fallback; end=start+strlen(start); }
    size_t n=fmin((size_t)(end-start),size-1);
    memcpy(out,start,n); out[n]=0;
    for (size_t i=0;i<n;i++) if ((unsigned char)out[i]<32) out[i]=' ';
}
#endif
