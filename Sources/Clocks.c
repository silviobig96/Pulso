/* Opt-in diagnostics. IOReport is not a stable API. Never infer clocks from a
   different chip. Refuse any channel whose active states do not match. */
#include "Extras.h"
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <math.h>
#include <dlfcn.h>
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
static int gpuChannels, gpuStates;

/* Only the two-sample CLI diagnostic calls this, never the menu bar. */
void pulsoGPUClockDiagnostic(void) {
    if (!tables[2].count) puts("GPU · tabla de frecuencias no disponible o incompatible");
    else if (!streams[1].token || !streams[1].subscribed) puts("GPU · sin acceso a las frecuencias");
    else if (!gpuChannels) puts("GPU · sin muestras del canal de frecuencia");
    else if (gpuStates<0) puts("GPU · canal de estados no reconocido");
    else if (gpuStates!=tables[2].count)
        printf("GPU · %d estados activos y %d frecuencias en la tabla. Lectura omitida.\n",gpuStates,tables[2].count);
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
        for (CFIndex off=0;off<CFDataGetLength(d);off+=8) {
            uint32_t hz;
            memcpy(&hz,CFDataGetBytePtr(d)+off,4);
            if (!hz) continue;
            double mhz=hz/1e6;
            int pos=tables[i].count;
            if (mhz<50 || (pos && mhz<tables[i].mhz[pos-1])) { tables[i].count=0; break; }
            tables[i].mhz[pos]=mhz;
            tables[i].count++;
        }
    }
    CFRelease(d);
}
static void start(void) {
    tried=1;
    if (!symbols()) return;
    io_registry_entry_t pm=IORegistryEntryFromPath(kIOMainPortDefault,"IODeviceTree:/arm-io/pmgr");
    if (!pm) return;
    loadTable(pm,0,CFSTR("voltage-states1-sram"));
    loadTable(pm,1,CFSTR("voltage-states5-sram"));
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
static void collect(Stream *s,int gpu,double *sum,double *time) {
    if (gpu) { gpuChannels=0; gpuStates=-1; }
    if (!s->token || !s->subscribed) return;
    Dict now=sample(s->token,s->subscribed,NULL);
    Dict diff=now && s->previous ? delta(s->previous,now,NULL) : NULL;
    if (s->previous) CFRelease(s->previous);
    s->previous=now;
    if (!diff) return;
    CFArrayRef items=CFDictionaryGetValue(diff,CFSTR("IOReportChannels"));
    CFIndex length=items && CFGetTypeID(items)==CFArrayGetTypeID()?CFArrayGetCount(items):0;
    if (gpu) gpuChannels=length>0;
    for (CFIndex i=0;i<length;i++) {
        Dict d=CFArrayGetValueAtIndex(items,i);
        if (!d || CFGetTypeID(d)!=CFDictionaryGetTypeID()) continue;
        int g=group(channel(d),gpu);
        if (g<0 || !tables[g].count) continue;
        int n=count(d),used=0;
        if (n<1 || n>70) continue;
        double num=0,den=0;
        for (int j=0;j<n;j++) {
            CFStringRef label=state(d,j);
            if (!label || CFGetTypeID(label)!=CFStringGetTypeID()) {used=-1; break;}
            if (CFEqual(label,CFSTR("IDLE")) || CFEqual(label,CFSTR("OFF")) ||
                CFEqual(label,CFSTR("DOWN"))) continue;
            if (used>=tables[g].count) { used++; continue; }
            double active=ticks(d,j);
            num+=active*tables[g].mhz[used++]; den+=active;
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
    if (!tried) start();
    if (!ready) return;
    double sum[3]={0},time[3]={0};
    for (int i=0;i<2;i++) collect(&streams[i],i,sum,time);
    if (time[0]>0) h->mhzE=sum[0]/time[0];
    if (time[1]>0) h->mhzP=sum[1]/time[1];
    if (time[2]>0) h->mhzGPU=sum[2]/time[2];
}
