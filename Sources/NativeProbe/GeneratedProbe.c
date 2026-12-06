#include "NativeProbe.h"

uint32_t bs_aot_probe(void) {
    uint32_t eax = UINT32_C(42);
    eax = (uint32_t)(eax + UINT32_C(23));
    eax = (uint32_t)(eax ^ UINT32_C(255));
    eax = (uint32_t)(eax - UINT32_C(4));
    return eax;
}
