#include "Usage.h"
#ifdef PULSO_MOCK_PROCESSES
#include "FakeProcesses.h"
#else
#include <libproc.h>
#include <sys/resource.h>
#include <sys/proc_info.h>
#include <mach/mach_time.h>
#include <unistd.h>
#include <IOKit/pwr_mgt/IOPMLib.h>
#include <CoreFoundation/CoreFoundation.h>
#endif

/* Only the current account, no arguments, browser titles or paths retained. */
enum { MAX_PROCS=4096 };
static ProcessCounter *prior,*current;
static PulseProcess *rows;
static int oldCount, size;
static double when;
static int awakeFor(CFDictionaryRef assertions,int pid) {
    if (!assertions) return 0;
    CFNumberRef key=CFNumberCreate(NULL,kCFNumberIntType,&pid);
    if (!key) return 0;
    CFArrayRef values=(CFArrayRef)CFDictionaryGetValue(assertions,key);
    CFRelease(key);
    if (!values || CFGetTypeID(values)!=CFArrayGetTypeID()) return 0;
    for (CFIndex i=0;i<CFArrayGetCount(values);i++) {
        CFDictionaryRef row=(CFDictionaryRef)CFArrayGetValueAtIndex(values,i);
        if (!row || CFGetTypeID(row)!=CFDictionaryGetTypeID()) continue;
        CFStringRef type=CFDictionaryGetValue(row,kIOPMAssertionTypeKey);
        CFNumberRef level=CFDictionaryGetValue(row,kIOPMAssertionLevelKey);
        int state=0;
        if (!type || !level || CFGetTypeID(level)!=CFNumberGetTypeID() ||
            !CFNumberGetValue(level,kCFNumberIntType,&state) || !state) continue;
        if (CFEqual(type,CFSTR("PreventUserIdleSystemSleep")) ||
            CFEqual(type,CFSTR("PreventSystemSleep")) ||
            CFEqual(type,CFSTR("PreventUserIdleDisplaySleep"))) return 1;
    }
    return 0;
}
void pulsoAppsReset(void) {
    free(prior); free(current); free(rows);
    prior=current=NULL; rows=NULL; size=oldCount=0; when=0;
}
static int fetch(int pid,ProcessCounter *v) {
    struct rusage_info_v4 base={0};
    int ok=0;
#ifdef RUSAGE_INFO_V6
    struct rusage_info_v6 fresh={0};
    if (proc_pid_rusage(pid,RUSAGE_INFO_V6,(rusage_info_t *)&fresh)==0) {
        base.ri_user_time=fresh.ri_user_time; base.ri_system_time=fresh.ri_system_time;
        base.ri_proc_start_abstime=fresh.ri_proc_start_abstime;
        base.ri_phys_footprint=fresh.ri_phys_footprint;
        v->nanojoules=fresh.ri_energy_nj; v->energyAvailable=1; ok=1;
    }
#endif
    if (!ok && proc_pid_rusage(pid,RUSAGE_INFO_V4,(rusage_info_t *)&base)!=0) return 0;
    v->pid=pid; v->birth=base.ri_proc_start_abstime; v->bytes=base.ri_phys_footprint;
    v->cpuTicks=base.ri_user_time+base.ri_system_time; v->wallTicks=mach_absolute_time();
    return 1;
}
int pulsoApps(double now) {
    if (!prior) {
        prior=calloc(MAX_PROCS,sizeof *prior); current=calloc(MAX_PROCS,sizeof *current);
        rows=calloc(MAX_PROCS,sizeof *rows);
        if (!prior || !current || !rows) {pulsoAppsReset();return 0;}
    }
    int cores=(int)sysconf(_SC_NPROCESSORS_ONLN);
    pid_t ids[MAX_PROCS];
    int bytes=proc_listpids(PROC_UID_ONLY,getuid(),ids,sizeof ids);
    int count=bytes>0 ? bytes/(int)sizeof(pid_t) : 0;
    CFDictionaryRef assertions=NULL;
    IOPMCopyAssertionsByProcess(&assertions);
    size=0;
    for(int i=0;i<count && i<MAX_PROCS;i++) {
        if (ids[i]<=0) continue;
        ProcessCounter v={0};
        if (!fetch(ids[i],&v)) continue;
        const ProcessCounter *old=bsearch(&v,prior,oldCount,sizeof *prior,orderPID);
        if (old && old->birth==v.birth) {
            memcpy(v.label,old->label,sizeof v.label);
        } else {
            char path[PROC_PIDPATHINFO_MAXSIZE]={0}, name[128]={0};
            if (proc_name(v.pid,name,sizeof name-1)<=0) continue;
            proc_pidpath(v.pid,path,sizeof path-1);
            copyLabel(v.label,sizeof v.label,path,name);
        }
        current[size]=v;
        rows[size]=measureProcess(&current[size],old,now-when,cores);
        rows[size].awake=awakeFor(assertions,v.pid);
        size++;
    }
    if (assertions) CFRelease(assertions);
    /* Sort only the lookup buffer to keep borrowed labels paired with rows. */
    memcpy(prior,current,(size_t)size*sizeof *prior);
    qsort(prior,size,sizeof *prior,orderPID);
    oldCount=size; when=now;
    return size;
}
PulseProcess pulsoProcess(int i) {
    return i>=0 && i<size ? rows[i] : (PulseProcess){0};
}
