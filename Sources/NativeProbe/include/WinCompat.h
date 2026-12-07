#ifndef BS_WIN_COMPAT_H
#define BS_WIN_COMPAT_H
#include "NativeRuntime.h"
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

/* Single-owner host service ABI, NOT Win32 exports or x86 calling conventions.
   All handles and guest addresses are local to the context. Callbacks are
   synchronous and must not reenter it. 0 is an invalid handle/address. */
typedef struct bs_win_context bs_win_context;
typedef int32_t (*bs_size_callback)(void *context, const char *path, uint64_t *size);
enum { BS_WIN_OK=0, BS_WIN_FILE_NOT_FOUND=2, BS_WIN_INVALID_HANDLE=6,
       BS_WIN_NOT_ENOUGH_MEMORY=8, BS_WIN_INVALID_DATA=13,
       BS_WIN_INVALID_PARAMETER=87, BS_WIN_TOO_MANY_OPEN_FILES=4,
       BS_WIN_READ_FAULT=30 };
bs_win_context *bs_win_create(void *user, bs_size_callback size, bs_read_callback read, uint32_t memory_capacity);
void bs_win_destroy(bs_win_context *ctx);
uint32_t bs_win_last_error(const bs_win_context *ctx);
uint32_t bs_win_open(bs_win_context *ctx, const char *relative_path);
int32_t bs_win_close(bs_win_context *ctx, uint32_t handle);
int32_t bs_win_size(bs_win_context *ctx, uint32_t handle, uint64_t *size);
int32_t bs_win_seek(bs_win_context *ctx, uint32_t handle, int64_t delta, uint32_t origin, uint64_t *position);
int32_t bs_win_read(bs_win_context *ctx, uint32_t handle, uint8_t *destination, uint32_t count, uint32_t *actual);
uint32_t bs_win_alloc(bs_win_context *ctx, uint32_t bytes, uint32_t alignment);
int32_t bs_win_mem_read(bs_win_context *ctx, uint32_t address, void *output, uint32_t count);
int32_t bs_win_mem_write(bs_win_context *ctx, uint32_t address, const void *input, uint32_t count);
uint64_t bs_win_ticks_ms(bs_win_context *ctx);
uint32_t bs_win_fixture(void);
#ifdef __cplusplus
}
#endif
#endif
