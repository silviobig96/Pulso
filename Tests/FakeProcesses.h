#pragma once
#include <assert.h>
#include <stdio.h>
#include <sys/types.h>
#include <unistd.h>
#ifdef __APPLE__
#include <sys/resource.h>
#endif
#ifndef _SC_NPROCESSORS_ONLN
#define _SC_NPROCESSORS_ONLN 58
#endif
#define sysconf(x) 12
#define PROC_PIDPATHINFO_MAXSIZE 1024
#define PROC_UID_ONLY 3
/* Use the SDK's layouts when present. Older SDKs may only define v4.
   Keep both simulated calls available on non-Darwin test hosts. */
#ifndef RUSAGE_INFO_V4
#define RUSAGE_INFO_V4 4
struct rusage_info_v4 { uint64_t ri_user_time,ri_system_time,ri_proc_start_abstime,ri_phys_footprint; };
typedef void *rusage_info_t;
#endif
#ifndef RUSAGE_INFO_V6
#define RUSAGE_INFO_V6 6
struct rusage_info_v6 { uint64_t ri_user_time,ri_system_time,ri_proc_start_abstime,ri_phys_footprint,ri_energy_nj; };
#endif
static int step;
static int proc_listpids(int type,uid_t uid,void *to,int bytes) {
    assert(type==PROC_UID_ONLY && uid==getuid());
    pid_t ids[]={40,30,39,90};
    assert(bytes>=(int)sizeof ids); memcpy(to,ids,sizeof ids);
    return sizeof ids;
}
static uint64_t mach_absolute_time(void) {return 100+step*100;}
static int proc_pid_rusage(int pid,int variant,rusage_info_t *ptr) {
    if (pid==90) return -1;
    if (variant==6) {
        if (pid==30) return -1;
        struct rusage_info_v6 *v=(void *)ptr;
        v->ri_user_time=step*300;
        v->ri_energy_nj=4000000000ULL*step;
        v->ri_proc_start_abstime=pid==39 ? step : 1;
        v->ri_phys_footprint=1048576*14;
    } else {
        struct rusage_info_v4 *v=(void *)ptr;
        v->ri_user_time=step*120;
    }
    return 0;
}
static int proc_name(int pid,char *buffer,int size) {
    return snprintf(buffer,size,"test-%d",pid);
}
static int proc_pidpath(int pid,char *buffer,int size) {
    if (pid==30) return 0;
    return snprintf(buffer,size,"/Applications/Mac.app/Contents/Helper.app/Contents/MacOS/Helper");
}
typedef const void *CFDictionaryRef,*CFNumberRef,*CFArrayRef,*CFStringRef;
typedef long CFIndex;
static const int assertions=1,array=2,record=3,level=4;
static int key;
#define kCFNumberIntType 1
#define kIOPMAssertionTypeKey ((const void *)"kind")
#define kIOPMAssertionLevelKey ((const void *)"level")
#define CFSTR(s) ((const void *)(s))
#define CFGetTypeID(v) (*(const int *)(v))
#define CFArrayGetTypeID() 2
#define CFDictionaryGetTypeID() 3
#define CFNumberGetTypeID() 4
#define CFEqual(x,y) (!strcmp(x,y))
static void CFRelease(const void *i) {}
static CFNumberRef CFNumberCreate(void *p,int kind,int *pid){ key=*pid; return &key; }
static void IOPMCopyAssertionsByProcess(CFDictionaryRef *a) { *a=&assertions; }
static const void *CFDictionaryGetValue(CFDictionaryRef dict,const void *k) {
    if (dict==&assertions) return *(const int *)k==40 ? &array : NULL;
    return !strcmp(k,"kind") ? (const void *)"PreventUserIdleSystemSleep" : (const void *)&level;
}
static int CFNumberGetValue(const void *n,int k,int *value) { *value=1; return 1; }
static int CFArrayGetCount(CFArrayRef v) { return 1; }
static CFDictionaryRef CFArrayGetValueAtIndex(CFArrayRef v,int i) { return &record; }
