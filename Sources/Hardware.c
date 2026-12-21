#include "Compatibility.h"
#include <stdio.h>
#include "Usage.h"
#include <mach/mach.h>
#include <mach/processor_info.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/IOKitKeys.h>
#include <CoreFoundation/CoreFoundation.h>
#include <sys/sysctl.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <net/if.h>
#include <net/route.h>
#include <net/if_dl.h>
#include <unistd.h>
#include <libproc.h>

/* Only while Equipo is visible. No drives or interface names are retained. */
static struct {
    double time,rx,tx,read,write,cpu;
    unsigned count;
    PulseTopology topology;
    uint32_t ticks[64][4];
} last;
static int integer(const char *key) {
    int n=0; size_t z=sizeof n;
    return sysctlbyname(key,&n,&z,NULL,0) ? -1 : n;
}
static int clusterMap(char *letters,int total) {
    io_registry_entry_t root=IORegistryEntryFromPath(kIOMainPortDefault,"IODeviceTree:/cpus");
    if (!root) return 0;
    io_iterator_t it=0;
    kern_return_t status=IORegistryEntryGetChildIterator(root,kIODeviceTreePlane,&it);
    IOObjectRelease(root);
    if (status!=KERN_SUCCESS) return 0;
    int found=0, duplicate=0;
    io_registry_entry_t cpu;
    while ((cpu=IOIteratorNext(it))) {
        CFTypeRef idValue=IORegistryEntryCreateCFProperty(cpu,CFSTR("logical-cpu-id"),kCFAllocatorDefault,0);
        CFTypeRef type=IORegistryEntryCreateCFProperty(cpu,CFSTR("cluster-type"),kCFAllocatorDefault,0);
        int32_t index=-1;
        char name[16]={0};
        if (idValue && CFGetTypeID(idValue)==CFNumberGetTypeID()) {
            if (!CFNumberGetValue(idValue,kCFNumberSInt32Type,&index)) index=-1;
        } else if (idValue && CFGetTypeID(idValue)==CFDataGetTypeID() && CFDataGetLength(idValue)==4)
            memcpy(&index,CFDataGetBytePtr(idValue),4);
        if (type && CFGetTypeID(type)==CFDataGetTypeID() && CFDataGetLength(type)>0)
            name[0]=CFDataGetBytePtr(type)[0];
        else if (type && CFGetTypeID(type)==CFStringGetTypeID())
            CFStringGetCString(type,name,sizeof name,kCFStringEncodingASCII);
        if (index>=0 && index<total && name[0]) {
            if (letters[index]) duplicate=1;
            letters[index]=name[0]; found++;
        }
        if (type) CFRelease(type);
        if (idValue) CFRelease(idValue);
        IOObjectRelease(cpu);
    }
    IOObjectRelease(it);
    return duplicate ? -1 : found;
}
static PulseTopology inventory(int chip,int total) {
    int levels=integer("hw.nperflevels"), counts[3]={0};
    if (levels<1 || levels>3) return (PulseTopology){0};
    char name[3][32]={{0}},key[64],letters[64]={0};
    const char *names[]={name[0],name[1],name[2]};
    for (int i=0;i<levels;i++) {
        snprintf(key,sizeof key,"hw.perflevel%d.logicalcpu",i);
        counts[i]=integer(key);
        snprintf(key,sizeof key,"hw.perflevel%d.name",i);
        size_t size=sizeof name[i]-1;
        if (sysctlbyname(key,name[i],&size,NULL,0)) name[i][0]=0;
    }
    int mapped=clusterMap(letters,total);
    if (mapped && mapped!=total) return (PulseTopology){0};
    return pulseTopology(chip,levels,counts,names,total,mapped ? letters : NULL);
}
static void cores(mach_port_t port,PulseHardware *out) {
    natural_t count=0;
    mach_msg_type_number_t n=0;
    processor_info_array_t info=NULL;
    if (host_processor_info(port,PROCESSOR_CPU_LOAD_INFO,&count,&info,&n)!=KERN_SUCCESS) return;
    if (count && count<=64 && n>=count*CPU_STATE_MAX) {
        if (last.count!=count) last.topology=inventory(out->chip,(int)count);
        PulseTopology *t=&last.topology;
        out->coresE=t->count[0]; out->coresP=t->count[1]; out->coresS=t->count[2];
        out->verified=t->verified;
        double usage[64],means[3];
        for (int i=0;i<t->total;i++) {
            integer_t *a=info+i*CPU_STATE_MAX;
            uint32_t ticks[]={a[CPU_STATE_USER],a[CPU_STATE_SYSTEM],a[CPU_STATE_NICE],a[CPU_STATE_IDLE]};
            usage[i]=last.count==count ? cpuPercent(ticks,last.ticks[i]) : NAN;
            memcpy(last.ticks[i],ticks,sizeof ticks);
        }
        pulseCoreMeans(t,usage,means);
        out->efficiency=means[0]; out->performance=means[1]; out->superUsage=means[2];
        last.count=count;
    } else last.count=0;
    vm_deallocate(mach_task_self(),(vm_address_t)info,n*sizeof(*info));
}
static double field(CFTypeRef root,CFStringRef name) {
    if (!root || CFGetTypeID(root)!=CFDictionaryGetTypeID()) return NAN;
    CFNumberRef n=CFDictionaryGetValue((CFDictionaryRef)root,name);
    double v=NAN;
    if (n && CFGetTypeID(n)==CFNumberGetTypeID()) CFNumberGetValue(n,kCFNumberDoubleType,&v);
    return v;
}
static void deviceStats(int gpu,double *x,double *y) {
    *x=NAN; *y=NAN;
    io_iterator_t it=0;
    const char *classname=gpu ? "IOAccelerator" : "IOBlockStorageDriver";
    if (IOServiceGetMatchingServices(kIOMainPortDefault,IOServiceMatching(classname),&it)!=KERN_SUCCESS) return;
    io_service_t service;
    while ((service=IOIteratorNext(it))) {
        CFTypeRef props=IORegistryEntryCreateCFProperty(service,
            gpu?CFSTR("PerformanceStatistics"):CFSTR("Statistics"),kCFAllocatorDefault,0);
        if (gpu) {
            *x=fmax(*x,validValue(field(props,CFSTR("Device Utilization %")),0,100));
        } else {
            double r=field(props,CFSTR("Bytes (Read)")),w=field(props,CFSTR("Bytes (Write)"));
            if (r>=0 && w>=0) { *x=fmax(0,*x)+r; *y=fmax(0,*y)+w; }
        }
        if (props) CFRelease(props);
        IOObjectRelease(service);
    }
    IOObjectRelease(it);
}
static void network(double *rx,double *tx) {
    *rx=*tx=NAN;
    int mib[]={CTL_NET,PF_ROUTE,0,0,NET_RT_IFLIST2,0};
    size_t size=0;
    if (sysctl(mib,6,NULL,&size,NULL,0) || !size || size>4194304) return;
    char *data=malloc(size);
    if (!data) return;
    if (!sysctl(mib,6,data,&size,NULL,0)) {
        for (size_t pos=0;pos+4<=size;) {
            struct if_msghdr2 *m=(void *)(data+pos);
            size_t length=m->ifm_msglen;
            if (length<4 || length>size-pos) break;
            if (m->ifm_type==RTM_IFINFO2 && length>=sizeof *m) {
                char name[IF_NAMESIZE]={0};
                if (if_indextoname(m->ifm_index,name) && strncmp(name,"en",2)==0) {
                    *rx=fmax(0,*rx)+m->ifm_data.ifi_ibytes;
                    *tx=fmax(0,*tx)+m->ifm_data.ifi_obytes;
                }
            }
            pos+=length;
        }
    }
    free(data);
}
PulseHardware pulsoHardware(double now,int frequencies) {
    PulseHardware h={NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,-1,pulsoChipID(),0,0,0,0,NAN};
    double dt=last.time ? now-last.time : 0;
    mach_port_t port=mach_host_self();
    cores(port,&h);
    vm_statistics64_data_t stats={0};
    mach_msg_type_number_t n=HOST_VM_INFO64_COUNT;
    if (host_statistics64(port,HOST_VM_INFO64,(host_info64_t)&stats,&n)==KERN_SUCCESS)
        h.compressed=stats.compressor_page_count*(double)vm_page_size/1073741824.0;
    mach_port_deallocate(mach_task_self(),port);
    struct xsw_usage swap={0}; size_t len=sizeof swap;
    if (!sysctlbyname("vm.swapusage",&swap,&len,NULL,0)) h.swap=swap.xsu_used/1073741824.0;
    h.pressure=integer("kern.memorystatus_vm_pressure_level");
    h.fan0=pulsoFan(0,now); h.fan1=pulsoFan(1,now);
    pulsoHealth(&h.health,&h.cycles);
    double unused,r,w,rx,tx;
    deviceStats(1,&h.gpu,&unused);
    deviceStats(0,&r,&w);
    network(&rx,&tx);
    h.diskRead=rateMB(r,last.read,dt); h.diskWrite=rateMB(w,last.write,dt);
    h.down=rateMB(rx,last.rx,dt); h.up=rateMB(tx,last.tx,dt);
    last.rx=rx; last.tx=tx; last.read=r; last.write=w;
    struct rusage_info_v4 info={0};
    if (!proc_pid_rusage(getpid(),RUSAGE_INFO_V4,(rusage_info_t *)&info)) h.ownMiB=info.ri_phys_footprint/1048576.0;
    struct rusage usage={0};
    if (!getrusage(RUSAGE_SELF,&usage)) {
        double total=usage.ru_utime.tv_sec+usage.ru_stime.tv_sec+
                     (usage.ru_utime.tv_usec+usage.ru_stime.tv_usec)/1e6;
        if (dt>0) h.ownCPU=100*(total-last.cpu)/dt;
        last.cpu=total;
    }
    last.time=now;
    pulsoClocks(&h,frequencies);
    return h;
}
void pulsoHardwareReset(void) {
    memset(&last,0,sizeof last);
    pulsoClocks(NULL,0);
}
