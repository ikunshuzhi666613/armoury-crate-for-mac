#include "smc.h"

#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <string.h>

// These mirror Apple's private SMCKeyData_t layout (80 bytes on both
// x86_64 and arm64). We keep the struct in C so the layout is guaranteed.
typedef struct {
    uint8_t major;
    uint8_t minor;
    uint8_t build;
    uint8_t reserved;
    uint16_t release;
} SMCVersion;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
} SMCPLimitData;

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t dataAttributes;
} SMCKeyInfoData;

typedef struct {
    uint32_t key;
    SMCVersion vers;
    SMCPLimitData pLimitData;
    SMCKeyInfoData keyInfo;
    uint8_t result;
    uint8_t status;
    uint8_t data8;
    uint32_t data32;
    uint8_t bytes[32];
} SMCKeyData_t;

_Static_assert(sizeof(SMCKeyData_t) == 80, "unexpected SMCKeyData_t layout");

#define KERNEL_INDEX_SMC 2
#define SMC_CMD_READ_BYTES 5
#define SMC_CMD_WRITE_BYTES 6
#define SMC_CMD_READ_INDEX 8
#define SMC_CMD_READ_KEYINFO 9

static io_connect_t gConn = 0;
static int gOpen = 0;

static kern_return_t smc_call(uint32_t index, SMCKeyData_t *input, SMCKeyData_t *output) {
    size_t inputSize = sizeof(SMCKeyData_t);
    size_t outputSize = sizeof(SMCKeyData_t);
    if (!gOpen || gConn == 0) return kIOReturnNotOpen;
    return IOConnectCallStructMethod(gConn, index, input, inputSize, output, &outputSize);
}

int smc_open(void) {
    if (gOpen) return 0;
    io_service_t service = IOServiceGetMatchingService(kIOMainPortDefault,
                                                       IOServiceMatching("AppleSMC"));
    if (service == 0) return -1;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &gConn);
    IOObjectRelease(service);
    if (kr != KERN_SUCCESS || gConn == 0) return -2;
    gOpen = 1;
    return 0;
}

void smc_close(void) {
    if (gOpen && gConn != 0) {
        IOServiceClose(gConn);
        gConn = 0;
        gOpen = 0;
    }
}

int smc_is_open(void) { return gOpen; }

static uint32_t fourcc(const char *s) {
    uint32_t v = 0;
    for (int i = 0; i < 4 && s[i]; i++) v = (v << 8) | (uint8_t)s[i];
    return v;
}

uint32_t smc_key_count(void) {
    uint8_t bytes[32];
    uint32_t size = 0, type = 0;
    if (smc_read_key(fourcc("#KEY"), bytes, &size, &type) != 0) return 0;
    if (size < 4) return 0;
    // ui32 is stored big-endian by the SMC.
    return ((uint32_t)bytes[0] << 24) | ((uint32_t)bytes[1] << 16) |
           ((uint32_t)bytes[2] << 8) | (uint32_t)bytes[3];
}

uint32_t smc_key_at(uint32_t index) {
    SMCKeyData_t in, out;
    memset(&in, 0, sizeof(in));
    memset(&out, 0, sizeof(out));
    in.data8 = SMC_CMD_READ_INDEX;
    in.data32 = index;
    if (smc_call(KERNEL_INDEX_SMC, &in, &out) != KERN_SUCCESS) return 0;
    return out.key;
}

int smc_read_key(uint32_t key, uint8_t *out, uint32_t *size, uint32_t *type) {
    SMCKeyData_t in, res;
    memset(&in, 0, sizeof(in));
    memset(&res, 0, sizeof(res));

    in.key = key;
    in.data8 = SMC_CMD_READ_KEYINFO;
    kern_return_t kr = smc_call(KERNEL_INDEX_SMC, &in, &res);
    if (kr != KERN_SUCCESS || res.result != 0) return -2;

    uint32_t dataSize = res.keyInfo.dataSize;
    if (dataSize > 32) return -3;

    uint32_t dataType = res.keyInfo.dataType;

    memset(&in, 0, sizeof(in));
    in.key = key;
    in.keyInfo.dataSize = dataSize;
    in.data8 = SMC_CMD_READ_BYTES;
    memset(&res, 0, sizeof(res));
    kr = smc_call(KERNEL_INDEX_SMC, &in, &res);
    if (kr != KERN_SUCCESS || res.result != 0) return -4;

    memcpy(out, res.bytes, dataSize);
    if (size) *size = dataSize;
    if (type) *type = dataType;
    return 0;
}

int smc_write_key(uint32_t key, const uint8_t *data, uint32_t size, uint32_t type) {
    if (size == 0 || size > 32) return -1;

    // Confirm the key exists and is readable before attempting a write.
    SMCKeyData_t in, res;
    memset(&in, 0, sizeof(in));
    memset(&res, 0, sizeof(res));
    in.key = key;
    in.data8 = SMC_CMD_READ_KEYINFO;
    if (smc_call(KERNEL_INDEX_SMC, &in, &res) != KERN_SUCCESS || res.result != 0) return -2;

    uint32_t dataType = type ? type : res.keyInfo.dataType;

    memset(&in, 0, sizeof(in));
    memset(&res, 0, sizeof(res));
    in.key = key;
    in.data8 = SMC_CMD_WRITE_BYTES;
    in.keyInfo.dataSize = size;
    in.keyInfo.dataType = dataType;
    memcpy(in.bytes, data, size);
    if (smc_call(KERNEL_INDEX_SMC, &in, &res) != KERN_SUCCESS) return -3;
    if (res.result != 0) return -4;
    return 0;
}
