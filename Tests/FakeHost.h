#pragma once
/* Read-only macOS test double. Linked in the portable tests only.
   Modes 1-3 simulate unavailable SMC, discharge and missing battery.
   Modes 4-6 cover idle sensors, partial fallback and a hot CPU. */
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include <string.h>
#include <assert.h>
#include <limits.h>
#include <math.h>
#include <stdio.h>
#include "Meter.h"
typedef uint32_t io_service_t, mach_port_t, io_connect_t, io_iterator_t, mach_msg_type_number_t;
typedef char io_name_t[128];
typedef void *host_info_t,*host_info64_t;
typedef const void *CFTypeRef, *CFDictionaryRef, *CFMutableDictionaryRef, *CFStringRef, *CFBooleanRef, *CFNumberRef;
typedef struct {uint32_t cpu_ticks[4];} host_cpu_load_info_data_t;
typedef struct {uint32_t internal_page_count,purgeable_count,wire_count,compressor_page_count;} vm_statistics64_data_t;
enum {kCFNumberSInt64Type=0,HOST_CPU_LOAD_INFO,HOST_CPU_LOAD_INFO_COUNT,HOST_VM_INFO64_COUNT,HOST_VM_INFO64,CPU_STATE_USER=0,CPU_STATE_SYSTEM,CPU_STATE_NICE,CPU_STATE_IDLE};
#define CFSTR(x) ((const void*)(x))
#define vm_page_size 16384
#define kCFAllocatorDefault NULL
#define kIOMainPortDefault 0
#define KERN_SUCCESS 0
static int mode, counter;
static const char *fakeBrand="Apple M2 Max";
static int noBattery, noFans;
static uint32_t sampleCPU,sampleGPU;
static const int64_t zero=0,one=1,twenty=20000,v=12000,load=19100,lim=60,full=100,ma=-500;
static const int dict=17, child=18;
static const int64_t temp=3079;
static int CFDictionaryGetTypeID(void){return 0;}
static int CFBooleanGetTypeID(void){return 1;}
static int CFNumberGetTypeID(void){return 2;}
static int CFGetTypeID(CFTypeRef v){return (v==&dict||v==&child)?0:2;}
static int CFBooleanGetValue(CFTypeRef v){return *(const int *)v;}
static int CFNumberGetValue(CFTypeRef v,int unused,int64_t *r){*r=*(const int64_t *)v;return 1;}
static const void *CFDictionaryGetValue(CFDictionaryRef root, CFStringRef key) {
 if(!strcmp(key,"PowerTelemetryData")||!strcmp(key,"AdapterDetails")) return &dict;
 static const int64_t design=10000, nominal=9100, raw=8950, cycles=161;
 if(!strcmp(key,"BatteryData") && (root==&child || mode==7 || mode==8)) return &child;
 if(!strcmp(key,"CycleCount") && mode>=7) return &cycles;
 if(!strcmp(key,"DesignCapacity") && mode>=7 && root==&child) return &design;
 if(!strcmp(key,"NominalChargeCapacity") && (mode==7 || mode==9) && root==&child) return &nominal;
 if(!strcmp(key,"AppleRawMaxCapacity") && mode==8 && root==&child) return &raw;
 if(!strcmp(key,"Temperature") && root==&child) return &temp;
 if(!strcmp(key,"ExternalConnected")) return mode==2?&zero:&one;
 if(!strcmp(key,"CurrentCapacity")||!strcmp(key,"MaxCapacity"))return &full;
 if(!strcmp(key,"Watts")) return &lim;
 if(!strcmp(key,"SystemLoad")) return &load;
 if(!strcmp(key,"SystemPowerIn")) return &twenty;
 if(!strcmp(key,"Voltage")) return &v;
 if(!strcmp(key,"InstantAmperage")) return &ma;
 return NULL;
}
static void CFRelease(CFTypeRef n){}
static void IOObjectRelease(int n){}
static void IOServiceClose(int n){}
static const char *IOServiceMatching(const char*n){return n;}
static int IOServiceGetMatchingService(int p,const char*n){return (noBattery||mode==3)?0:(!strcmp(n,"AppleSmartBatteryPack")?2:1);}
static int IOServiceGetMatchingServices(int p,const char*n,io_iterator_t*r){*r=1;return mode==0 || mode>=4?0:1;}
static int IOIteratorNext(io_iterator_t i){return 1;}
static void IORegistryEntryGetName(int s,char *n){strcpy(n,"AppleSMCKeysEndpoint");}
static int mach_task_self(void){return 1;}
static int IOServiceOpen(int n,int m,int x,io_connect_t*c){*c=2;return 0;}
static int IORegistryEntryCreateCFProperties(int s,CFMutableDictionaryRef*p,void*a,int n){*p=s==2?&child:&dict;return 0;}
static int mach_host_self(void){return 1;}
static void mach_port_deallocate(int self, int h){}
static int sysctlbyname(const char*k,void*data,size_t*n,void*in,size_t z) {
 if (!strcmp(k,"hw.memsize")) *(uint64_t*)data=32ULL<<30; else strcpy(data,fakeBrand);
 return 0;
}
static int host_statistics(int h,int i,host_info_t ptr,mach_msg_type_number_t *n) {
 ++counter;
 *(host_cpu_load_info_data_t*)ptr=(host_cpu_load_info_data_t){{counter*2,0,0,counter*8}};
 return 0;
}
static int host_statistics64(int h,int i,host_info64_t ptr,mach_msg_type_number_t*n){
 *(vm_statistics64_data_t*)ptr=(vm_statistics64_data_t){65536,0,65536,65536}; return 0;
}
static int IOConnectCallStructMethod(int s,int selector,const void*in,size_t len,void*out,size_t*n){
 assert(selector==2&&len==80&&*n==80);
 const uint8_t *u=in;
 uint8_t *o=out;
 uint32_t k=*(const uint32_t*)in;
 assert(u[42]==5||u[42]==9);
 int isV=k==0x42304156, isA=k==0x42304143;
 if(noBattery) assert(!isV && !isA && k!=code4("PDTR"));
 if(noFans && k==code4("FNum")) {
    if(u[42]==9) {
        uint32_t info[2]={1,code4("ui8 ")};
        memcpy(o+28,info,8);
    } else o[48]=0;
    return 0;
 }
 if(noFans) assert(k!=code4("F0Ac") && k!=code4("F1Ac"));
 if(u[42]==9) {
  uint32_t info[2]={(isV||isA)?2:4, isV?0x75693136:(isA?0x73693136:0x666c7420)};
  memcpy(o+28,info,8);
 } else {
  if(isV||isA) { int16_t val=isV?12000:-1000;memcpy(o+48,&val,2);}
  else {
   float val=k==0x50535452?29.25:(k==0x50445452?17.25:50.0);
   if ((k>>24)=='T' && mode>=4) {
       val=6.7f;
       if (k==sampleCPU) val=54;
       if (k==sampleGPU) val=38;
       if (mode==5 && k==0x54703031) val=42;
       if (mode==5 && k==0x54703035) val=48;
       if (mode==5 && k==0x54673066) val=40;
       if (mode==6 && k==0x54434d62) val=60;
       if (mode==6 && k==0x54434d7a) val=75;
   }
   memcpy(o+48,&val,4);
  }
 }
 return 0;
}
