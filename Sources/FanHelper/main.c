// Armoury Fan Helper — root-only bridge to the G614JV ACPI EC fan mailbox.
//
// The Mac is spoofed as Mac17,9, so AppleSMC reports FNum=0. The real fans are
// CPU (CFAN), GPU (GFAN) and southbridge/mid (SFAN). Their tach bytes live in the
// EC aperture at 0xFE700600, and fan curves are read/written through the WMNB
// mailbox at 0xFE700C00. These registers are reached via the root-only
// AppleACPIPlatformExpert ACPI address-space user client.
//
// Commands:
//   armouryfan status   -> JSON: CPU/GPU/mid RPM and current fan-mode bytes
//   armouryfan set 30   -> all three fans to a flat 30% firmware fan curve
//   armouryfan auto     -> restore the captured firmware defaults
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <sys/stat.h>
#include <IOKit/IOKitLib.h>
#include <mach/mach.h>

#define FAN_MEM_BASE  0xFE700600ULL
#define MB_BASE       0xFE700B00ULL
#define MC_BASE       0xFE700C00ULL

#define OFF_FA1L      0x02
#define OFF_FA2L      0x24
#define OFF_FA3L      0x22
#define OFF_M6CB      0xCB
#define OFF_MBEC      0xEC
#define OFF_FANM      0xF9
#define OFF_MC58      0x58
#define OFF_MC5C      0x5C
#define OFF_MC60      0x60
#define OFF_MC64      0x64
#define OFF_MC68      0x68
#define OFF_MC6C      0x6C
#define OFF_MC7C      0x7C
#define OFF_MC7D      0x7D

#define CURVE_PATH    "/usr/local/libexec/armouryfan-baseline"

static const uint32_t kFanDevs[3] = {0x00110024u, 0x00110025u, 0x00110032u};

struct ACPIParam {
    uint64_t value;
    uint32_t spaceID;
    union { uint64_t addr64; struct { unsigned offset:16, function:3, device:5, bus:8, segment:16, reserved:16; } pci; } address;
    uint32_t bitWidth;
    uint32_t bitOffset;
    uint32_t options;
} __attribute__((packed));

static io_connect_t gConn = 0;

static int acpiOpen(void) {
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault,
                                                   IOServiceMatching("AppleACPIPlatformExpert"));
    if (!svc) return -1;
    kern_return_t kr = IOServiceOpen(svc, mach_task_self(), 0, &gConn);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS ? 0 : -2;
}

static int acpiRead(uint64_t addr, uint32_t *value) {
    struct ACPIParam p;
    memset(&p, 0, sizeof(p));
    p.value = ~0ULL;
    p.spaceID = 0; // SystemMemory
    p.address.addr64 = addr;
    p.bitWidth = 32;
    size_t outSize = sizeof(p);
    kern_return_t kr = IOConnectCallStructMethod(gConn, 0, &p, sizeof(p), &p, &outSize);
    if (kr != KERN_SUCCESS) return -1;
    *value = (uint32_t)p.value;
    return 0;
}

static int acpiWrite(uint64_t addr, uint32_t value) {
    struct ACPIParam p;
    memset(&p, 0, sizeof(p));
    p.value = value;
    p.spaceID = 0; // SystemMemory
    p.address.addr64 = addr;
    p.bitWidth = 32;
    size_t outSize = 0;
    return IOConnectCallStructMethod(gConn, 1, &p, sizeof(p), NULL, &outSize) == KERN_SUCCESS ? 0 : -1;
}

static int read8(uint64_t addr, uint8_t *value) {
    uint32_t word;
    if (acpiRead(addr & ~3ULL, &word)) return -1;
    *value = (uint8_t)((word >> ((addr & 3) * 8)) & 0xFF);
    return 0;
}

static int write8(uint64_t addr, uint8_t value) {
    uint32_t word;
    if (acpiRead(addr & ~3ULL, &word)) return -1;
    uint32_t shift = (uint32_t)(addr & 3) * 8;
    word = (word & ~(0xFFu << shift)) | ((uint32_t)value << shift);
    return acpiWrite(addr & ~3ULL, word);
}

static int readRPM(int index, uint32_t *rpm) {
    uint32_t w;
    if (index == 0) {
        if (acpiRead(FAN_MEM_BASE + 0x00, &w)) return -1;
        *rpm = (w >> 16) & 0xFFFF;
    } else if (index == 1) {
        if (acpiRead(FAN_MEM_BASE + 0x24, &w)) return -1;
        *rpm = w & 0xFFFF;
    } else {
        if (acpiRead(FAN_MEM_BASE + 0x20, &w)) return -1;
        *rpm = (w >> 16) & 0xFFFF;
    }
    return 0;
}

static int waitMailbox(void) {
    for (int i = 0; i < 2000; i++) {
        uint8_t flag = 0;
        if (read8(MC_BASE + OFF_MC7C, &flag)) return -1;
        if (flag != 1) return 0;
        usleep(1000);
    }
    return -2; // timeout
}

static int readCurve(uint32_t devid, uint8_t out[16]) {
    if (acpiWrite(MC_BASE + OFF_MC58, devid) ||
        acpiWrite(MC_BASE + OFF_MC5C, 0) ||
        write8(MC_BASE + OFF_MC7D, 1) ||
        write8(MC_BASE + OFF_MC7C, 1)) return -1;
    if (waitMailbox()) return -2;
    for (int i = 0; i < 4; i++) {
        uint32_t w;
        if (acpiRead(MC_BASE + OFF_MC6C + 4 * i, &w)) return -1;
        memcpy(out + 4 * i, &w, 4);
    }
    return 0;
}

static int writeCurve(uint32_t devid, const uint8_t curve[16]) {
    uint32_t words[4];
    memcpy(words, curve, 16);
    if (acpiWrite(MB_BASE + OFF_MBEC, devid) ||
        acpiWrite(MC_BASE + OFF_MC58, devid) ||
        acpiWrite(MC_BASE + OFF_MC5C, words[0]) ||
        acpiWrite(MC_BASE + OFF_MC60, words[1]) ||
        acpiWrite(MC_BASE + OFF_MC64, words[2]) ||
        acpiWrite(MC_BASE + OFF_MC68, words[3]) ||
        write8(MC_BASE + OFF_MC7D, 0) ||
        write8(MC_BASE + OFF_MC7C, 1)) return -1;
    return waitMailbox() ? -2 : 0;
}

struct Baseline {
    char magic[8];
    uint8_t curve[3][16];
    uint8_t fanm;
    uint8_t m6cb;
};

static int loadBaseline(struct Baseline *b) {
    FILE *f = fopen(CURVE_PATH, "rb");
    if (!f) return -1;
    size_t n = fread(b, 1, sizeof(*b), f);
    fclose(f);
    return n == sizeof(*b) && memcmp(b->magic, "AFANv1\0", 8) == 0 ? 0 : -2;
}

static int ensureBaseline(struct Baseline *b) {
    if (loadBaseline(b) == 0) return 0;
    memset(b, 0, sizeof(*b));
    memcpy(b->magic, "AFANv1\0", 8);
    for (int i = 0; i < 3; i++) {
        if (readCurve(kFanDevs[i], b->curve[i])) return -1;
    }
    if (read8(MB_BASE + OFF_FANM, &b->fanm) || read8(FAN_MEM_BASE + OFF_M6CB, &b->m6cb)) return -1;
    FILE *f = fopen(CURVE_PATH, "wb");
    if (!f) return -2;
    size_t n = fwrite(b, 1, sizeof(*b), f);
    fclose(f);
    chmod(CURVE_PATH, 0600);
    return n == sizeof(*b) ? 0 : -2;
}

static void printJSONError(const char *msg) {
    printf("{\"ok\":false,\"error\":\"%s\"}\n", msg);
}

static int cmdStatus(void) {
    uint32_t rpm[3] = {0, 0, 0};
    uint8_t fanm = 0, m6cb = 0;
    for (int i = 0; i < 3; i++) if (readRPM(i, &rpm[i])) return -1;
    if (read8(MB_BASE + OFF_FANM, &fanm) || read8(FAN_MEM_BASE + OFF_M6CB, &m6cb)) return -1;
    printf("{\"ok\":true,\"cpu\":%u,\"gpu\":%u,\"mid\":%u,\"fanm\":%u,\"m6cb\":%u}\n",
           rpm[0], rpm[1], rpm[2], fanm, m6cb);
    return 0;
}

static int isPercent(const char *s, int *out) {
    char *end = NULL;
    long v = strtol(s, &end, 10);
    if (!end || *end != '\0' || v < 0 || v > 100) return 0;
    *out = (int)v;
    return 1;
}

static int cmdSet(int percent) {
    struct Baseline base;
    if (ensureBaseline(&base)) return -1;
    if (write8(MB_BASE + OFF_FANM, 4) || write8(FAN_MEM_BASE + OFF_M6CB, 4)) return -2;
    for (int i = 0; i < 3; i++) {
        uint8_t curve[16];
        memcpy(curve, base.curve[i], 16);
        for (int j = 8; j < 16; j++) curve[j] = (uint8_t)percent;
        if (writeCurve(kFanDevs[i], curve)) return -3;
    }
    printf("{\"ok\":true,\"percent\":%d}\n", percent);
    return 0;
}

static int cmdAuto(void) {
    struct Baseline base;
    if (ensureBaseline(&base)) return -1;
    // Writing each curve through the mailbox also re-arms the fan controller;
    // put the original firmware mode bytes back last.
    for (int i = 0; i < 3; i++) {
        if (writeCurve(kFanDevs[i], base.curve[i])) return -2;
    }
    if (write8(MB_BASE + OFF_FANM, base.fanm) ||
        write8(FAN_MEM_BASE + OFF_M6CB, base.m6cb)) return -3;
    printf("{\"ok\":true}\n");
    return 0;
}

int main(int argc, char **argv) {
    if (geteuid() != 0) {
        printJSONError("requires setuid-root helper");
        return 77;
    }
    if (acpiOpen()) {
        printJSONError("cannot open AppleACPIPlatformExpert");
        return 1;
    }
    if (argc < 2) {
        printJSONError("usage: armouryfan status|set <0-100>|auto");
        return 2;
    }
    int rc = 1;
    if (!strcmp(argv[1], "status")) rc = cmdStatus();
    else if (!strcmp(argv[1], "auto")) rc = cmdAuto();
    else if (!strcmp(argv[1], "set") && argc == 3) {
        int pct = 0;
        if (!isPercent(argv[2], &pct)) { printJSONError("percent must be 0-100"); return 2; }
        rc = cmdSet(pct);
    } else {
        printJSONError("usage: armouryfan status|set <0-100>|auto");
        return 2;
    }
    if (rc != 0) printJSONError("ACPI fan mailbox operation failed");
    return rc == 0 ? 0 : 1;
}
