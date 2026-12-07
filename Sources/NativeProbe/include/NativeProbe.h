#ifndef BIOSHOCK_NATIVE_PROBE_H
#define BIOSHOCK_NATIVE_PROBE_H
#include <stdint.h>
#include "NativeRuntime.h"
#include "GameModule.h"
#ifdef __cplusplus
extern "C" {
#endif
uint32_t bs_aot_probe(void);
#ifdef __cplusplus
}
#endif
#endif
