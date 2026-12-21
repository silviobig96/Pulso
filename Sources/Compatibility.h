#ifndef PULSO_COMPATIBILITY_H
#define PULSO_COMPATIBILITY_H
#include <string.h>
#include <strings.h>
#include <stdint.h>
#include <math.h>
#include "Core.h"

/* Never surface arbitrary sysctl text in the public compatibility report. */
static inline int pulseIdentify(const char *brand) {
    if (!brand) return 0;
    if (!strcmp(brand,"Apple A18 Pro")) return 181;
    if (strncmp(brand,"Apple M",7) || brand[7]<'1' || brand[7]>'6') return 0;
    const char *variants[]={""," Pro"," Max"," Ultra"};
    for (int i=0;i<4;i++)
        if (!strcmp(brand+8,variants[i])) return (brand[7]-'0')*10+i;
    return 0;
}

enum { PulseEfficiency=0, PulsePerformance=1, PulseSuper=2 };
typedef struct {
    int count[3], kind[64], total, verified;
} PulseTopology;

static inline int pulseKind(const char *s) {
    if (!s) return -1;
    if (!strcasecmp(s,"Efficiency")) return PulseEfficiency;
    if (!strcasecmp(s,"Performance")) return PulsePerformance;
    if (!strcasecmp(s,"Super")) return PulseSuper;
    return -1;
}

/* hw.perflevel0 is fastest. Cluster letters in the device tree may be
   E/P, M/P or E/M/P. Match the entire inventory, never individual guesses. */
static inline PulseTopology pulseTopology(int chip,int levels,const int *counts,
    const char *const *names,int total,const char *clusters) {
    PulseTopology t={0};
    if (levels<1 || levels>3 || total<1 || total>64) return t;
    int order[3]={0}, sum=0, named=0;
    for (int i=0;i<levels;i++) {
        if (counts[i]<1 || counts[i]>64) return (PulseTopology){0};
        order[i]=pulseKind(names[i]);
        if (order[i]>=0) named++;
        else if (names[i] && names[i][0]) return (PulseTopology){0};
        sum+=counts[i];
    }
    if (sum!=total) return t;
    if (!named && levels==2 && ((chip>=10 && chip<50) || chip==181)) {
        order[0]=PulsePerformance; order[1]=PulseEfficiency;
    } else if (!named && levels==3 && chip/10==6) {
        order[0]=PulseSuper; order[1]=PulsePerformance; order[2]=PulseEfficiency;
    } else if (named!=levels) return t;
    int next=0;
    for (int i=levels-1;i>=0;i--) {
        int k=order[i];
        if (i+1<levels && k<=order[i+1]) return (PulseTopology){0};
        t.count[k]=counts[i];
        for (int j=0;j<counts[i];j++) t.kind[next++]=k;
    }
    t.total=total;
    if (!clusters) return t;
    const char *letters="EMPS";
    int mapped[64]={0},slot=levels-1;
    for (int k=0;k<4;k++) {
        int n=0;
        for (int j=0;j<total;j++) if (clusters[j]==letters[k]) {
            if (slot<0) return (PulseTopology){0};
            mapped[j]=order[slot]; n++;
        }
        if (!n) continue;
        if (n!=counts[slot]) return (PulseTopology){0};
        slot--;
    }
    if (slot!=-1) return (PulseTopology){0};
    memcpy(t.kind,mapped,sizeof(int)*total);
    t.verified=1;
    return t;
}

static inline void pulseCoreMeans(const PulseTopology *t,const double *usage,double *out) {
    double sum[3]={0}; int seen[3]={0};
    for (int i=0;i<t->total;i++) {
        int k=t->kind[i];
        if (isfinite(usage[i])) { sum[k]+=usage[i]; seen[k]++; }
    }
    for (int i=0;i<3;i++) out[i]=seen[i]?sum[i]/seen[i]:NAN;
}
#endif
