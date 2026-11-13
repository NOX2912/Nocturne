// Temperatursensoren auf Apple Silicon über den IOHID-Event-Dienst.
// Dafür gibt es keine öffentliche API; die Deklarationen unten sind privat,
// aber seit Jahren stabil (gleicher Weg wie Stats, iStat & Co.).
#include "CSensors.h"
#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <IOKit/hidsystem/IOHIDServiceClient.h>

typedef struct __IOHIDEvent *IOHIDEventRef;
extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type, int32_t options, int64_t timestamp);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

#define kEventTypeTemperature 15
#define kEventFieldTemperature (kEventTypeTemperature << 16)

double nocturne_max_temperature(char *name, int name_len) {
    static IOHIDEventSystemClientRef client = NULL;
    if (!client) {
        client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!client) return -1;
        int page = 0xff00, usage = 5; // AppleVendor / TemperatureSensor
        CFNumberRef p = CFNumberCreate(NULL, kCFNumberIntType, &page);
        CFNumberRef u = CFNumberCreate(NULL, kCFNumberIntType, &usage);
        const void *keys[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
        const void *vals[] = {p, u};
        CFDictionaryRef match = CFDictionaryCreate(NULL, keys, vals, 2,
            &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        IOHIDEventSystemClientSetMatching(client, match);
        CFRelease(match); CFRelease(p); CFRelease(u);
    }

    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (!services) return -1;

    double max = -1;
    for (CFIndex i = 0; i < CFArrayGetCount(services); i++) {
        IOHIDServiceClientRef service = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, kEventTypeTemperature, 0, 0);
        if (!event) continue;
        double t = IOHIDEventGetFloatValue(event, kEventFieldTemperature);
        CFRelease(event);
        if (t <= 0 || t >= 130 || t <= max) continue; // unplausible Werte verwerfen

        char product[128] = "";
        CFStringRef p = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
        if (p) {
            CFStringGetCString(p, product, sizeof product, kCFStringEncodingUTF8);
            CFRelease(p);
        }
        // "PMU tcal" ist ein konstanter Kalibrierwert (~52 °C), kein Messwert.
        if (strstr(product, "tcal")) continue;

        max = t;
        if (name && name_len > 0) strlcpy(name, product, name_len);
    }
    CFRelease(services);
    return max;
}
