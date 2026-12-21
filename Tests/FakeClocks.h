#pragma once
/* Minimal IOReport / CoreFoundation stand-ins for a single simulated channel. */
#include <string.h>
#include <stdint.h>

typedef const void *CFTypeRef, *CFArrayRef, *CFDictionaryRef;
typedef const char *CFStringRef;
typedef const uint8_t *CFDataRef;
typedef long CFIndex;
typedef unsigned io_service_t, io_registry_entry_t;
static int fakeList, fakeChannel, fakeChannels = 1;
static uint32_t fakeTable[64][2];
static int fakeEntries;
#define CFSTR(s) (s)
#define kCFAllocatorDefault NULL
#define kIOMainPortDefault 0
#define CFArrayGetTypeID() 1
#define CFDictionaryGetTypeID() 2
#define CFStringGetTypeID() 3
#define CFDataGetTypeID() 4
static int CFGetTypeID(CFTypeRef v) {
    if (v == &fakeList) return CFArrayGetTypeID();
    if (v == &fakeChannel) return CFDictionaryGetTypeID();
    if (v == fakeTable) return CFDataGetTypeID();
    return CFStringGetTypeID();
}
#define CFEqual(a,b) (strcmp((a),(b))==0)
#define CFStringHasPrefix(a,b) (strncmp((a),(b),strlen(b))==0)
#define CFStringHasSuffix(a,b) (strlen(a)>=strlen(b) && !strcmp((a)+strlen(a)-strlen(b),(b)))
#define CFDictionaryGetValue(d,k) (&fakeList)
#define CFArrayGetCount(a) fakeChannels
#define CFArrayGetValueAtIndex(a,i) (&fakeChannel)
#define CFDataGetLength(d) (fakeEntries*8)
#define CFDataGetBytePtr(d) (d)
#define CFRelease(p) ((void)(p))
#define IORegistryEntryCreateCFProperty(pm,k,alloc,options) ((const uint8_t *)fakeTable)
#define IORegistryEntryFromPath(port,path) 0
#define IOObjectRelease(p) ((void)(p))
/* No dynamic libraries or real system services in tests. */
#define dlopen(name,flags) NULL
#define dlsym(lib,name) NULL
