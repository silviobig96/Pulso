#include "Compatibility.h"
#ifdef PULSO_TEST_HOST
#include "FakeHost.h"
#else
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <mach/host_info.h>
#include <mach/vm_statistics.h>
#include <sys/sysctl.h>
#endif
#include <time.h>
#include <stdbool.h>

/* Read-only SMC user client. Only info (9) and read (5) requests.
   These optional, undocumented sensors are never required for startup. */
typedef struct {
    uint32_t key;
    uint8_t reserved[24];
    uint32_t size, type;
    uint8_t attributes, alignment[3], result, status, command, pad;
    uint32_t spare;
    uint8_t data[32];
} Packet;
_Static_assert(sizeof(Packet)==80 && offsetof(Packet,command)==42 &&
               offsetof(Packet,data)==48, "Unexpected SMC ABI");

typedef struct {
    const char *name;
    uint32_t length, kind;
    uint8_t flags;
    double retry;
} Sensor;
#define KEY(s) {.name=(s)}
static Sensor sensors[] = {
    KEY("PSTR"), KEY("PDTR"), KEY("B0AV"), KEY("B0AC"),
    KEY("TCMb"), KEY("TCMz"), KEY("F0Ac"), KEY("F1Ac"), KEY("FNum")
};
/* Bounded lists of four-byte SMC keys. Missing keys use readKey's backoff.
   See COMPATIBILIDAD.md for provenance and limits. */
enum { maxSensors=24 };
static Sensor cpuKeys[maxSensors], gpuKeys[maxSensors];
static int nCPU,nGPU,chipID,fanCount=-1;
int pulsoChipID(void) { return chipID; }
static int configure(Sensor *keys,const char *names) {
    size_t n=strlen(names);
    if (n%4 || n>4*maxSensors) return 0;
    for (size_t i=0;i<n/4;i++) keys[i]=(Sensor)KEY(names+4*i);
    return (int)(n/4);
}
static void profile(int chip) {
    const char *cpu="", *gpu="";
    switch (chip/10) {
        case 1:
            cpu="Tp01Tp05Tp0DTp0HTp0LTp0PTp0XTp0bTp09Tp0T";
            gpu="Tg05Tg0DTg0LTg0T"; break;
        case 2:
            cpu="Tp01Tp05Tp09Tp0DTp0XTp0bTp0fTp0jTp1hTp1tTp1pTp1l";
            gpu="Tg0fTg0j"; break;
        case 3:
            cpu="Tp04Tp05Tp06Tp0CTp0DTp0ETp0KTp0LTp0MTp0aTp0bTp0cTe04Te05Te06Te0GTe0HTe0ITe0PTe0QTe0RTe0STe0T";
            gpu="Tg04Tg05Tg0CTg0DTg0KTg0L"; break;
        case 4:
            cpu="Tp01Tp05Tp09Tp0DTp0VTp0YTp0bTp0eTe05Te0STe09Te0H";
            gpu=chip==40 ? "Tg0GTg0HTg0KTg0LTg0dTg0eTg0jTg0k" : "Tg1UTg1kTg0KTg0LTg0dTg0eTg0jTg0k"; break;
        case 5:
            cpu="Tp00Tp04Tp08Tp0CTp0GTp0KTp0OTp0RTp0UTp0XTp0aTp0dTp0gTp0jTp0mTp0pTp0uTp0y";
            gpu="Tg04Tg05Tg0CTg0DTg0GTg0HTg0KTg0L"; break;
        case 6: /* Candidate keys only, no exhaustive SMC scans. */
            cpu="Tp00Tp01Tp04Tp05Tp08Tp09Tp0CTp0DTe04Te05Te06Te0RTe0STe0T";
            gpu="Tg04Tg05Tg0CTg0DTg0GTg0HTg0KTg0L"; break;
        case 18:
            cpu="Tp00Tp04Tp08Tp0CTp0ETp0lTp0pTp0tTe04Te05Te06Te0RTe0STe0T";
            gpu="Tg04Tg05Tg0CTg0DTg0KTg0LTg0dTg0e"; break;
    }
    nCPU=configure(cpuKeys,cpu); nGPU=configure(gpuKeys,gpu);
}
#define NKEYS (sizeof(sensors)/sizeof(sensors[0]))
static io_connect_t smc;
static io_service_t battery;
static mach_port_t host;
static double retryOpen, nextThermal, retryPack;
static double lastC=NAN, lastPeak=NAN, lastGPU=NAN, lastBattery=NAN;
static int aggregateCPU, aggregatePeak;
static io_service_t pack;
static uint32_t prev[4];
static int haveCPU;
static double memorySize=NAN;

static bool readKey(Sensor *s, double time, Packet *out) {
    if (!smc || s->retry>time) return false;
    Packet in={.key=code4(s->name),.command=9};
    size_t n=sizeof(Packet);
    if (!s->length) {
        Packet info={0};
        if (IOConnectCallStructMethod(smc,2,&in,sizeof in,&info,&n)!=KERN_SUCCESS ||
            n!=sizeof(info) || info.result || !info.size || info.size>32) {
            s->retry=time+90; return false;
        }
        s->length=info.size; s->kind=info.type; s->flags=info.attributes;
    }
    in.size=s->length; in.type=s->kind; in.attributes=s->flags; in.command=5;
    n=sizeof(Packet);
    if (IOConnectCallStructMethod(smc,2,&in,sizeof in,out,&n)!=KERN_SUCCESS ||
        n!=sizeof(Packet) || out->result!=0) {
        s->retry=time+20; s->length=0; return false;
    }
    return true;
}
static double sensorValue(Sensor *s, double t) {
    Packet o={0};
    return readKey(s,t,&o) ? decodeScalar(s->kind,s->length,o.data) : NAN;
}
static double scalar(int idx,double t) { return sensorValue(&sensors[idx],t); }
static double groupTemperature(Sensor *keys,int n,double now,double *peak) {
    double values[maxSensors]={0};
    for (int i=0;i<n;i++) values[i]=sensorValue(&keys[i],now);
    return thermalMean(values,n,peak);
}
static void connectSMC(double now) {
    if (smc || now < retryOpen) return;
    retryOpen=now+60;
    io_iterator_t it=0;
    if (IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching("AppleSMC"),&it)!=KERN_SUCCESS) return;
    io_service_t svc;
    while ((svc=IOIteratorNext(it))!=0) {
        io_name_t name={0};
        IORegistryEntryGetName(svc,name);
        if (!strcmp(name,"AppleSMCKeysEndpoint") || !strcmp(name,"AppleSMC")) {
            io_connect_t link=0;
            if (IOServiceOpen(svc,mach_task_self(),0,&link)==KERN_SUCCESS) {
                smc=link;
                IOObjectRelease(svc);
                break;
            }
        }
        IOObjectRelease(svc);
    }
    IOObjectRelease(it);
}
static CFDictionaryRef dictionary(CFDictionaryRef root, CFStringRef key) {
    CFTypeRef obj=root?CFDictionaryGetValue(root,key):NULL;
    return obj && CFGetTypeID(obj)==CFDictionaryGetTypeID() ? (CFDictionaryRef)obj : NULL;
}
static int64_t number(CFDictionaryRef root,CFStringRef key) {
    CFTypeRef v=root?CFDictionaryGetValue(root,key):NULL;
    int64_t n=INT64_MIN;
    if (!v) return n;
    if (CFGetTypeID(v)==CFBooleanGetTypeID()) return CFBooleanGetValue((CFBooleanRef)v);
    if (CFGetTypeID(v)==CFNumberGetTypeID() &&
        CFNumberGetValue((CFNumberRef)v,kCFNumberSInt64Type,&n)) return n;
    return INT64_MIN;
}
static CFMutableDictionaryRef readRegistry(void) {
    if (!battery) battery=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSmartBattery"));
    CFMutableDictionaryRef data=NULL;
    if (battery && IORegistryEntryCreateCFProperties(battery,&data,kCFAllocatorDefault,0)!=KERN_SUCCESS) {
        IOObjectRelease(battery); battery=0; return NULL;
    }
    return data;
}
/* Some macOS releases move Temperature to AppleSmartBatteryPack. */
static double readPackC(CFDictionaryRef b, CFDictionaryRef bd, double t) {
    double c=packC(number(b,CFSTR("Temperature")));
    if (!isfinite(c)) c=packC(number(bd,CFSTR("Temperature")));
    if (isfinite(c)) return c;
    if (!pack && t>=retryPack) {
        retryPack=t+60;
        pack=IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("AppleSmartBatteryPack"));
    }
    if (!pack) return NAN;
    CFMutableDictionaryRef d=NULL;
    if (IORegistryEntryCreateCFProperties(pack,&d,kCFAllocatorDefault,0)!=KERN_SUCCESS) {
        IOObjectRelease(pack); pack=0; return NAN;
    }
    c=packC(number(dictionary(d,CFSTR("BatteryData")),CFSTR("Temperature")));
    if (d) CFRelease(d);
    return c;
}
static void readThermals(PulseSample *p, CFDictionaryRef b, CFDictionaryRef bd) {
    double t=p->timestamp;
    if (t>=nextThermal) {
        nextThermal=t+5.0;
        lastC=chipID/10==6 ? NAN : dieC(scalar(4,t));        /* CPU die average */
        lastPeak=chipID/10==6 ? NAN : dieC(scalar(5,t));     /* CPU die maximum */
        aggregateCPU=isfinite(lastC); aggregatePeak=isfinite(lastPeak);
        if (!aggregateCPU || !aggregatePeak) {
            double maximum=NAN;
            double mean=groupTemperature(cpuKeys,nCPU,t,&maximum);
            if (!aggregateCPU) lastC=mean;
            if (!aggregatePeak) lastPeak=maximum;
        }
        /* Reject contradictory max readings instead of displaying a fake peak. */
        if (isfinite(lastC) && lastPeak<lastC) { lastPeak=NAN; aggregatePeak=0; }
        lastGPU=groupTemperature(gpuKeys,nGPU,t,NULL);
        lastBattery=b ? readPackC(b,bd,t) : NAN;
    }
    p->cpuC=lastC; p->cpuHotC=lastPeak; p->gpuC=lastGPU; p->batteryC=b ? lastBattery : NAN;
    p->cpuFromDie=aggregateCPU; p->peakFromDie=aggregatePeak;
}
static void readPower(PulseSample *p) {
    double t=p->timestamp;
    CFMutableDictionaryRef b=readRegistry();
    CFDictionaryRef tl=dictionary(b,CFSTR("PowerTelemetryData"));
    CFDictionaryRef ad=dictionary(b,CFSTR("AdapterDetails"));
    CFDictionaryRef bd=dictionary(b,CFSTR("BatteryData"));
    int64_t ext=number(b,CFSTR("ExternalConnected"));
    p->external=(ext==0 || ext==1)?(int)ext:-1;
    p->limitW=p->external==1?validValue(number(ad,CFSTR("Watts")),1,500):NAN;
    double cur=number(b,CFSTR("CurrentCapacity")), full=number(b,CFSTR("MaxCapacity"));
    p->percent=cur>=0 && full>0 ? validValue(100*cur/full,0,100) : NAN;
    connectSMC(t);
    p->loadW=validValue(scalar(0,t),0.05,500);
    p->fastLoad=isfinite(p->loadW);
    if (!p->fastLoad) p->loadW=validValue(fromMW(number(tl,CFSTR("SystemLoad"))),0.05,500);
    p->hasBattery=b && number(b,CFSTR("BatteryInstalled"))!=0;
    if (!p->hasBattery) {
        p->inputW=p->limitW=p->percent=p->batteryW=NAN;
        p->external=-1;
        readThermals(p,NULL,NULL);
        if (b) CFRelease(b);
        return;
    }
    p->inputW=p->external==0?NAN:validValue(scalar(1,t),0,500);
    p->fastInput=isfinite(p->inputW);
    if (!p->fastInput && p->external!=0) p->inputW=fromMW(number(tl,CFSTR("SystemPowerIn")));

    double mv=validValue(number(b,CFSTR("Voltage")),5000,24000);
    if (!isfinite(mv)) mv=validValue(number(bd,CFSTR("Voltage")),5000,24000);
    Packet v={0},a={0};
    p->batteryW=NAN;
    if (readKey(&sensors[2],t,&v) && readKey(&sensors[3],t,&a) &&
        sensors[2].length==2 && sensors[3].length==2 &&
        sensors[2].kind==code4("ui16") && sensors[3].kind==code4("si16")) {
        p->batteryW=packSMC(v.data,a.data,mv);
    }
    p->fastBattery=isfinite(p->batteryW);
    if (!p->fastBattery) {
        double ma=currentMA(number(b,CFSTR("InstantAmperage")));
        if (!isfinite(ma)) ma=currentMA(number(b,CFSTR("Amperage")));
        if (!isfinite(ma)) ma=currentMA(number(bd,CFSTR("Amperage")));
        p->batteryW=batteryWatts(mv,ma);
        if (!isfinite(p->batteryW)) {
            int64_t raw=number(tl,CFSTR("BatteryPower"));
            if (raw>=4294567296LL && raw<=4294967295LL) raw-=4294967296LL;
            p->batteryW=validValue(raw/1000.0,-400,400);
        }
    }
    readThermals(p,b,bd);
    if (b) CFRelease(b);
}
static void readHost(PulseSample *p) {
    if (!host) {
        host=mach_host_self();
        uint64_t ram=0; size_t n=sizeof ram;
        if (!sysctlbyname("hw.memsize",&ram,&n,NULL,0) && ram>0) memorySize=ram/1073741824.0;
        char chip[128]={0}; n=sizeof chip - 1;
        chipID=sysctlbyname("machdep.cpu.brand_string",chip,&n,NULL,0) ? 0 : pulseIdentify(chip);
        profile(chipID);
    }
    p->chip=chipID;
    p->cpu=NAN; p->ramGiB=NAN; p->totalGiB=memorySize;
    host_cpu_load_info_data_t cpu={0};
    mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(host,HOST_CPU_LOAD_INFO,(host_info_t)&cpu,&n)==KERN_SUCCESS) {
        uint32_t now[]={cpu.cpu_ticks[CPU_STATE_USER],cpu.cpu_ticks[CPU_STATE_SYSTEM],
                        cpu.cpu_ticks[CPU_STATE_NICE],cpu.cpu_ticks[CPU_STATE_IDLE]};
        if (haveCPU) p->cpu=cpuPercent(now,prev);
        memcpy(prev,now,sizeof prev); haveCPU=1;
    }
    vm_statistics64_data_t stats={0};
    n=HOST_VM_INFO64_COUNT;
    if (host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&stats,&n)==KERN_SUCCESS) {
        p->ramGiB=usedGiB(stats.internal_page_count,stats.purgeable_count,stats.wire_count,
                           stats.compressor_page_count,vm_page_size,memorySize);
    }
}
PulseSample pulseRead(void) {
    PulseSample p={0};
    struct timespec now={0}; clock_gettime(CLOCK_MONOTONIC,&now);
    p.timestamp=now.tv_sec+now.tv_nsec/1e9;
    readHost(&p);
    readPower(&p);
    return p;
}
void pulseClose(void) {
    if (smc) { IOServiceClose(smc); smc=0; }
    if (battery) { IOObjectRelease(battery); battery=0; }
    if (pack) { IOObjectRelease(pack); pack=0; }
    if (host) { mach_port_deallocate(mach_task_self(),host); host=0; }
    for (size_t k=0;k<NKEYS;k++) { sensors[k].retry=0; sensors[k].length=0; }
    chipID=nCPU=nGPU=0; fanCount=-1; memorySize=NAN;
    haveCPU=0; retryOpen=nextThermal=retryPack=0; lastC=lastPeak=lastGPU=lastBattery=NAN;
    pulseClear();
}

double pulsoFan(int number,double now) {
    if (number<0 || number>1) return NAN;
    if (fanCount<0 && smc) {
        Packet value={0};
        if (readKey(&sensors[8],now,&value)) {
            fanCount=sensors[8].length==1 && sensors[8].kind==code4("ui8 ") ? value.data[0] : 2;
        }
    }
    if (fanCount>=0 && number>=fanCount) return NAN;
    return validValue(scalar(6+number,now),0,12000);
}
/* Some systems publish capacities inside BatteryData. MaxCapacity alone
   can be a normalized charge percentage, so it is never used here. */
static void readHealth(CFDictionaryRef b,double *percent,double *cycles) {
    CFDictionaryRef bd=dictionary(b,CFSTR("BatteryData"));
    double full=number(b,CFSTR("NominalChargeCapacity"));
    if (full<=0) full=number(bd,CFSTR("NominalChargeCapacity"));
    if (full<=0) full=number(b,CFSTR("AppleRawMaxCapacity"));
    if (full<=0) full=number(bd,CFSTR("AppleRawMaxCapacity"));
    double design=number(b,CFSTR("DesignCapacity"));
    if (design<=0) design=number(bd,CFSTR("DesignCapacity"));
    double count=number(b,CFSTR("CycleCount"));
    if (count<0) count=number(bd,CFSTR("CycleCount"));
    if (!isfinite(*percent) && design>0 && full>0)
        *percent=validValue(100*full/design,1,120);
    if (!isfinite(*cycles)) *cycles=validValue(count,0,50000);
}
void pulsoHealth(double *percent,double *cycles) {
    *percent=NAN; *cycles=NAN;
    CFMutableDictionaryRef b=readRegistry();
    if (!b) return;
    if (number(b,CFSTR("BatteryInstalled"))==0) { CFRelease(b); return; }
    readHealth(b,percent,cycles);
    CFRelease(b);
    if (pack && (!isfinite(*percent) || !isfinite(*cycles))) {
        CFMutableDictionaryRef d=NULL;
        if (IORegistryEntryCreateCFProperties(pack,&d,kCFAllocatorDefault,0)==KERN_SUCCESS && d) {
            readHealth(d,percent,cycles);
            CFRelease(d);
        }
    }
}
