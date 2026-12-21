#include "Core.h"
#include "Usage.h"
#include <mach/mach.h>
#include <mach/processor_info.h>
#include <IOKit/IOKitLib.h>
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
    uint32_t ticks[64][4];
} last;
static int integer(const char *key) {
    int n=0; size_t z=sizeof n;
    return sysctlbyname(key,&n,&z,NULL,0) ? -1 : n;
}
static void cores(mach_port_t port,PulseHardware *out) {
    int small=integer("hw.perflevel1.logicalcpu");
    int big=integer("hw.perflevel0.logicalcpu");
    if (small<1 || big<1 || small+big>64) return;
    natural_t count=0;
    mach_msg_type_number_t n=0;
    processor_info_array_t info=NULL;
    if (host_processor_info(port,PROCESSOR_CPU_LOAD_INFO,&count,&info,&n)!=KERN_SUCCESS) return;
    if (count==(unsigned)(small+big) && n>=count*CPU_STATE_MAX) {
        double sum[2]={0}; int seen[2]={0};
        for (unsigned i=0;i<count;i++) {
            integer_t *a=info+i*CPU_STATE_MAX;
            uint32_t t[]={a[CPU_STATE_USER],a[CPU_STATE_SYSTEM],a[CPU_STATE_NICE],a[CPU_STATE_IDLE]};
            if (last.count==count) {
                int g=i>=(unsigned)small;
                double pct=cpuPercent(t,last.ticks[i]);
                if (isfinite(pct)) { sum[g]+=pct; seen[g]++; }
            }
            memcpy(last.ticks[i],t,sizeof t);
        }
        if (seen[0]) out->efficiency=sum[0]/seen[0];
        if (seen[1]) out->performance=sum[1]/seen[1];
        last.count=count;
    }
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
    PulseHardware h={NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,NAN,-1};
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
