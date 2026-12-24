#ifndef ARMOURY_CSMC_H
#define ARMOURY_CSMC_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Open a connection to the AppleSMC IOKit service. Returns 0 on success.
int smc_open(void);

/// Close the connection (safe to call when not open).
void smc_close(void);

/// Whether a connection is currently open.
int smc_is_open(void);

/// Number of keys advertised by the SMC (from "#KEY"). Returns 0 on failure.
uint32_t smc_key_count(void);

/// Key name at a given index (0 ... key_count-1). Returns 0 on failure.
uint32_t smc_key_at(uint32_t index);

/// Read a key's value. `out` must have room for at least 32 bytes.
/// `size` receives the byte count, `type` receives the four-char code.
/// Returns 0 on success, negative on failure.
int smc_read_key(uint32_t key, uint8_t *out, uint32_t *size, uint32_t *type);

/// Write a key's value. `data` must hold `size` bytes (max 32).
/// Returns 0 on success, negative on failure. Writes to AppleSMC are only
/// meaningful for writable keys such as F0Md / F0Tg (fan control).
int smc_write_key(uint32_t key, const uint8_t *data, uint32_t size, uint32_t type);

#ifdef __cplusplus
}
#endif

#endif
