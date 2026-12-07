#include "GameModule.h"

/* A developer-provided, reviewed local adapter may implement
   bs_local_game_adapter_abi(). No executable game code ships here.
   Reporting an ABI version is NOT proof that the game entry works. */
#if __has_include("LocalGameModule.inc")
#include "LocalGameModule.inc"
uint32_t bs_game_adapter_abi(void) { return bs_local_game_adapter_abi(); }
#else
uint32_t bs_game_adapter_abi(void) { return 0; }
#endif
