/* Opt-in diagnostics. Use only this chip's clock tables. IOReport is not
   a stable API, so reject activity we cannot map to a frequency. */
#include "Extras.h"
#ifdef PULSO_MOCK_CLOCKS
#include "FakeClocks.h"
#else
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <dlfcn.h>
#endif
#include <math.h>
#include <string.h>
#include <stdio.h>

typedef CFDictionaryRef Dict;
typedef struct {
    Dict channels, previous, subscribed;
    CFTypeRef token;
} Stream;
static Stream streams[2];
static struct { int count; double mhz[64]; } tables[3];
static Dict (*copyGroup)(CFStringRef,CFStringRef,uint64_t,uint64_t,uint64_t);
static CFTypeRef (*subscribe)(void *,Dict,Dict *,uint64_t,CFTypeRef);
static Dict (*sample)(CFTypeRef,Dict,CFTypeRef);
static Dict (*delta)(Dict,Dict,CFTypeRef);
static CFStringRef (*channel)(Dict);
static CFStringRef (*state)(Dict,int);
static int (*count)(Dict);
static uint64_t (*ticks)(Dict,int);
static int tried, ready;
static int gpuChannels, gpuStates, gpuUnmapped;

/* Only the two-sample CLI diagnostic calls this, never the menu bar. */
void pulsoGPUClockDiagnostic(void) {
    if (!tables[2].count) puts("GPU · tabla de frecuencias no disponible o incompatible");
    else if (!streams[1].token || !streams[1].subscribed) puts("GPU · sin acceso a las frecuencias");
    else if (!gpuChannels) puts("GPU · sin muestras del canal de frecuencia");
    else if (gpuUnmapped)
        printf("GPU · P%d registró actividad sin una frecuencia asociada. Lectura omitida.\n",gpuUnmapped);
    else if (gpuStates<0) puts("GPU · canal de estados no reconocido o ambiguo");
    else if (gpuStates!=tables[2].count)
        printf("GPU · %d estados y %d frecuencias en la tabla. Lectura omitida.\n",gpuStates,tables[2].count);
    else puts("GPU · sin tiempo de actividad medible en los estados disponibles");
}
static int symbols(void) {
    static void *lib;
    if (!lib) lib=dlopen("/usr/lib/libIOReport.dylib",RTLD_LOCAL|RTLD_LAZY);
    if (!lib) return 0;
#define RESOLVE(fn,name) do { fn=dlsym(lib,"IOReport" name); if (!fn) return 0; } while (0)
    RESOLVE(copyGroup,"CopyChannelsInGroup");
    RESOLVE(subscribe,"CreateSubscription");
    RESOLVE(sample,"CreateSamples");
    RESOLVE(delta,"CreateSamplesDelta");
    RESOLVE(channel,"ChannelGetChannelName");
    RESOLVE(state,"StateGetNameForIndex");
    RESOLVE(count,"StateGetCount");
    RESOLVE(ticks,"StateGetResidency");
    return 1;
}
static void loadTable(io_service_t pm,int i,CFStringRef key) {
    CFDataRef d=IORegistryEntryCreateCFProperty(pm,key,kCFAllocatorDefault,0);
    if (!d) return;
    if (CFGetTypeID(d)==CFDataGetTypeID() && CFDataGetLength(d)<=512 && CFDataGetLength(d)%8==0) {
        int gap=0;
        for (CFIndex off=0;off<CFDataGetLength(d);off+=8) {
            uint32_t hz;
            memcpy(&hz,CFDataGetBytePtr(d)+off,4);
            if (!hz) {
                if (i==2 && tables[i].count) gap=1;
                continue;
            }
            /* A zero inside the GPU table must not shift later P states. */
            if (gap) { tables[i].count=0; break; }
            double mhz=hz/1e6;
            int pos=tables[i].count;
            if (mhz<50 || (pos && mhz<tables[i].mhz[pos-1])) { tables[i].count=0; break; }
            tables[i].mhz[pos]=mhz;
            tables[i].count++;
        }
    }
    CFRelease(d);
}
static void start(int chip) {
    tried=1;
    if (!symbols()) return;
    io_registry_entry_t pm=IORegistryEntryFromPath(kIOMainPortDefault,"IODeviceTree:/arm-io/pmgr");
    if (!pm) return;
    /* Only label legacy CPU channels on families with that layout. */
    if (chip>=10 && chip<50) {
        loadTable(pm,0,CFSTR("voltage-states1-sram"));
        loadTable(pm,1,CFSTR("voltage-states5-sram"));
    }
    loadTable(pm,2,CFSTR("voltage-states9"));
    IOObjectRelease(pm);
    for (int i=0;i<2;i++) {
        if (i ? !tables[2].count : !(tables[0].count || tables[1].count)) continue;
        Stream *s=&streams[i];
        s->channels=copyGroup(i?CFSTR("GPU Stats"):CFSTR("CPU Stats"),
             i?CFSTR("GPU Performance States"):CFSTR("CPU Complex Performance States"),0,0,0);
        if (s->channels) s->token=subscribe(NULL,s->channels,&s->subscribed,0,NULL);
        if (s->token && s->subscribed) ready=1;
    }
}
static int group(CFStringRef name,int gpu) {
    if (!name || CFGetTypeID(name)!=CFStringGetTypeID()) return -1;
    if (gpu) return CFEqual(name,CFSTR("GPUPH")) ? 2 : -1;
    if (CFStringHasSuffix(name,CFSTR("CPM"))) return -1;
    if (CFStringHasPrefix(name,CFSTR("ECPU"))) return 0;
    if (CFStringHasPrefix(name,CFSTR("PCPU"))) return 1;
    return -1;
}
/* GPUPH can expose OFF and P1..P15 for eight or thirteen clock entries.
   Validate every label, even if its residency is zero. P1 maps to entry 0.
   The extra suffix is harmless only when none of it accrued any time. */
static int gpuLabelMatches(CFStringRef label,int index) {
    const CFStringRef expected[]={
        CFSTR("OFF"), CFSTR("P1"),  CFSTR("P2"),  CFSTR("P3"),
        CFSTR("P4"),  CFSTR("P5"),  CFSTR("P6"),  CFSTR("P7"),
        CFSTR("P8"),  CFSTR("P9"),  CFSTR("P10"), CFSTR("P11"),
        CFSTR("P12"), CFSTR("P13"), CFSTR("P14"), CFSTR("P15")
    };
    return index>=0 && index<16 && CFEqual(label,expected[index]);
}
static void collect(Stream *s,int gpu,double *sum,double *time) {
    if (gpu) { gpuChannels=0; gpuStates=-1; gpuUnmapped=0; }
    if (!s->token || !s->subscribed) return;
    Dict now=sample(s->token,s->subscribed,NULL);
    Dict diff=now && s->previous ? delta(s->previous,now,NULL) : NULL;
    if (s->previous) CFRelease(s->previous);
    s->previous=now;
    if (!diff) return;
    CFArrayRef items=CFDictionaryGetValue(diff,CFSTR("IOReportChannels"));
    CFIndex length=items && CFGetTypeID(items)==CFArrayGetTypeID()?CFArrayGetCount(items):0;
    for (CFIndex i=0;i<length;i++) {
        Dict d=CFArrayGetValueAtIndex(items,i);
        if (!d || CFGetTypeID(d)!=CFDictionaryGetTypeID()) continue;
        int g=group(channel(d),gpu);
        if (g<0 || !tables[g].count) continue;
        if (gpu && ++gpuChannels>1) {
            /* A second GPUPH cannot be assigned to the same table safely. */
            sum[g]=time[g]=0;
            gpuStates=-1;
            break;
        }
        int n=count(d),used=0;
        if (n<1 || n>70) continue;
        int padded=gpu && n==16 && (tables[g].count==8 || tables[g].count==13);
        double num=0,den=0;
        for (int j=0;j<n;j++) {
            CFStringRef label=state(d,j);
            if (!label || CFGetTypeID(label)!=CFStringGetTypeID()) {used=-1; break;}
            if (padded) {
                if (!gpuLabelMatches(label,j)) { used=-1; break; }
                if (j>tables[g].count) {
                    if (ticks(d,j)!=0) { gpuUnmapped=j; used=-1; break; }
                    continue;
                }
            }
            if (CFEqual(label,CFSTR("IDLE")) || CFEqual(label,CFSTR("OFF")) ||
                CFEqual(label,CFSTR("DOWN"))) continue;
            if (used>=tables[g].count) { used++; continue; }
            uint64_t active=ticks(d,j);
            if (active>INT64_MAX) { used=-1; break; }
            num+=(double)active*tables[g].mhz[used++]; den+=(double)active;
        }
        if (gpu) gpuStates=used;
        if (used==tables[g].count) { sum[g]+=num; time[g]+=den; }
    }
    CFRelease(diff);
}
void pulsoClocks(PulseHardware *h,int active) {
    if (!active || !h) {
        if (!tried) return;
        for (int i=0;i<2;i++) {
            Stream *s=&streams[i];
            if (s->previous) CFRelease(s->previous);
            if (s->token) CFRelease(s->token);
            if (s->subscribed) CFRelease(s->subscribed);
            if (s->channels) CFRelease(s->channels);
        }
        memset(streams,0,sizeof streams); memset(tables,0,sizeof tables);
        ready=tried=0;
        return;
    }
    if (!tried) start(h->chip);
    if (!ready) return;
    double sum[3]={0},time[3]={0};
    for (int i=0;i<2;i++) collect(&streams[i],i,sum,time);
    if (time[0]>0) h->mhzE=sum[0]/time[0];
    if (time[1]>0) h->mhzP=sum[1]/time[1];
    if (time[2]>0) h->mhzGPU=sum[2]/time[2];
}
