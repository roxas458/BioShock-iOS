#ifndef BS_GAME_MODULE_H
#define BS_GAME_MODULE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Integration contract only. The optional source must be compiled at build
   time, not imported or loaded from the user's game folder. */
enum { BS_GAME_ADAPTER_ABI = 1 };
uint32_t bs_game_adapter_abi(void);
#ifdef __cplusplus
}
#endif
#endif
