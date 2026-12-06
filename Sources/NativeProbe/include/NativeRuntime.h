#ifndef BS_NATIVE_RUNTIME_H
#define BS_NATIVE_RUNTIME_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

/* Experimental host ABI; calls are synchronous, buffers are borrowed only
   during the callback. This is not a Win32 ABI or the game's entry point. */
enum { BS_HOST_ABI_VERSION = 1, BS_RUNTIME_OK = 0, BS_RUNTIME_BAD_ABI = 1,
       BS_RUNTIME_MEMORY_ERROR = 2, BS_RUNTIME_FILE_ERROR = 3 };
typedef int32_t (*bs_read_callback)(void *context, const char *path,
    uint64_t offset, uint8_t *destination, uint32_t capacity, uint32_t *actual);
typedef struct {
    uint32_t abi_version;
    uint32_t struct_size;
    void *context;
    bs_read_callback read_file;
} bs_host_v1;

typedef struct {
    uint32_t native_value;
    uint32_t byte_sum;
    uint32_t bytes_read;
    uint32_t guest_bytes_used;
} bs_runtime_report;

typedef struct {
    uint8_t *bytes;
    uint32_t capacity;
    uint32_t used;
} bs_guest_memory;

int32_t bs_guest_init(bs_guest_memory *memory, uint8_t *buffer, uint32_t capacity);
int32_t bs_guest_alloc(bs_guest_memory *memory, uint32_t size, uint32_t alignment, uint32_t *address);
int32_t bs_guest_read(const bs_guest_memory *memory, uint32_t address, void *output, uint32_t size);
int32_t bs_guest_write(bs_guest_memory *memory, uint32_t address, const void *input, uint32_t size);
int32_t bs_runtime_run(const bs_host_v1 *host, const char *path, bs_runtime_report *report);

#ifdef __cplusplus
}
#endif
#endif
