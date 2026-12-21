#ifndef PULSO_CORE_H
#define PULSO_CORE_H
#include "Meter.h"
#include <stddef.h>
#include <math.h>
#include <string.h>

static inline double validValue(double value, double low, double high) {
    return isfinite(value) && value >= low && value <= high ? value : NAN;
}
/* Sleeping clusters have been observed to return plausible-looking small
   numbers (for instance 6.7). Reject each such reading BEFORE averaging. */
static inline double dieC(double value) { return validValue(value, 15, 125); }
static inline double packC(int64_t raw) {
    return validValue((double)raw / 100.0, 1, 85);
}
static inline double thermalMean(const double *values, int n, double *peak) {
    double sum=0, maximum=NAN;
    int valid=0;
    for (int i=0;i<n;i++) {
        double c=dieC(values[i]);
        if (isfinite(c)) { sum+=c; maximum=fmax(maximum,c); valid++; }
    }
    if (peak) *peak=maximum;
    return valid?sum/valid:NAN;
}
static inline double fromMW(double value) { return validValue(value, 0, 500000) / 1000.0; }

/* IOKit may wrap a negative current into an unsigned 16- or 32-bit value. */
static inline double currentMA(int64_t raw) {
    if (raw >= 32768 && raw <= 65535) raw -= 65536;
    if (raw >= 4294934528LL && raw <= 4294967295LL) raw -= 4294967296LL;
    return validValue((double)raw, -30000, 30000);
}
static inline double batteryWatts(double mv, double ma) {
    return validValue(validValue(mv, 5000, 24000) * validValue(ma, -30000, 30000) / 1e6, -400, 400);
}
static inline double cpuPercent(const uint32_t *now, const uint32_t *prior) {
    /* user, system, nice, idle. Unsigned subtraction handles wrap. */
    double busy = (double)(now[0] - prior[0]) + (now[1] - prior[1]) + (now[2] - prior[2]);
    double total = busy + (now[3] - prior[3]);
    return total > 0 ? 100.0 * busy / total : NAN;
}
static inline double usedGiB(double internal, double purgeable, double wired, double compressed,
                             double pageSize, double totalGiB) {
    double used = (fmax(0, internal - purgeable) + wired + compressed) * pageSize / 1073741824.0;
    return validValue(used, 0, totalGiB);
}
static inline uint32_t code4(const char *s) {
    return (uint32_t)s[0]<<24 | (uint32_t)s[1]<<16 | (uint32_t)s[2]<<8 | (uint32_t)s[3];
}
static inline double decodeScalar(uint32_t type, uint32_t size, const uint8_t *bytes) {
    if (size == 4 && type == code4("flt ")) {
        float f;
        memcpy(&f, bytes, 4); /* Apple Silicon is little-endian */
        return isfinite(f) ? f : NAN;
    }
    if (size == 2 && (type == code4("sp78") || type == code4("sp96"))) {
        int16_t n = (int16_t)((uint16_t)bytes[0]<<8 | bytes[1]);
        return n / (type == code4("sp78") ? 256.0 : 64.0);
    }
    return NAN;
}
/* Require a plausible, unambiguous voltage match before decoding SMC current.
   Fall back to registry measurements if byte order cannot be established. */
static inline double packSMC(const uint8_t *volts, const uint8_t *amps, double refMV) {
    if (!isfinite(refMV)) return NAN;
    int a = volts[0] * 256 + volts[1], b = volts[1] * 256 + volts[0];
    int big = fabs(a - refMV) <= 1200, little = fabs(b - refMV) <= 1200;
    if (big == little) return NAN;
    int16_t ma = (int16_t)(big ? amps[0]*256 + amps[1] : amps[1]*256 + amps[0]);
    return batteryWatts(big ? a : b, ma);
}
#endif
