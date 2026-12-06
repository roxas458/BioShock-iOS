#include "NativeRuntime.h"
#include "NativeProbe.h"
#include <stddef.h>
#include <string.h>

int32_t bs_guest_init(bs_guest_memory *m, uint8_t *buffer, uint32_t capacity) {
    if (!m || !buffer || capacity < 4) return BS_RUNTIME_MEMORY_ERROR;
    memset(buffer, 0, capacity);
    m->bytes = buffer; m->capacity = capacity; m->used = 4;
    return BS_RUNTIME_OK;
}
int32_t bs_guest_alloc(bs_guest_memory *m, uint32_t size, uint32_t alignment, uint32_t *address) {
    if (!m || !m->bytes || !address || !size || !alignment ||
        (alignment & (alignment - 1)) || m->used > m->capacity) return BS_RUNTIME_MEMORY_ERROR;
    uint64_t start = ((uint64_t)m->used + alignment - 1) & ~((uint64_t)alignment - 1);
    if (start > m->capacity || size > m->capacity - start) return BS_RUNTIME_MEMORY_ERROR;
    *address = (uint32_t)start; m->used = (uint32_t)(start + size);
    return BS_RUNTIME_OK;
}
static int valid(const bs_guest_memory *m, uint32_t address, uint32_t size) {
    return m && m->bytes && m->used <= m->capacity && address >= 4 &&
        address <= m->used && size <= m->used - address;
}
int32_t bs_guest_read(const bs_guest_memory *m, uint32_t address, void *output, uint32_t size) {
    if (!output || !valid(m, address, size)) return BS_RUNTIME_MEMORY_ERROR;
    memmove(output, m->bytes + address, size); return BS_RUNTIME_OK;
}
int32_t bs_guest_write(bs_guest_memory *m, uint32_t address, const void *input, uint32_t size) {
    if (!input || !valid(m, address, size)) return BS_RUNTIME_MEMORY_ERROR;
    memmove(m->bytes + address, input, size); return BS_RUNTIME_OK;
}
int32_t bs_runtime_run(const bs_host_v1 *host, const char *path, bs_runtime_report *report) {
    if (!report) return BS_RUNTIME_BAD_ABI;
    memset(report, 0, sizeof(*report));
    if (!host || host->abi_version != BS_HOST_ABI_VERSION ||
        host->struct_size < sizeof(bs_host_v1) || !host->read_file || !path)
        return BS_RUNTIME_BAD_ABI;
    uint8_t arena[64], bytes[4] = {0}, roundtrip[4] = {0};
    uint32_t address = 0, actual = 0;
    bs_guest_memory memory;
    if (bs_guest_init(&memory, arena, sizeof(arena)) ||
        bs_guest_alloc(&memory, sizeof(bytes), 4, &address)) return BS_RUNTIME_MEMORY_ERROR;
    if (host->read_file(host->context, path, 0, bytes, sizeof(bytes), &actual) != 0 ||
        actual != sizeof(bytes)) return BS_RUNTIME_FILE_ERROR;
    if (bs_guest_write(&memory, address, bytes, actual) ||
        bs_guest_read(&memory, address, roundtrip, actual)) return BS_RUNTIME_MEMORY_ERROR;
    if (bs_guest_read(&memory, UINT32_MAX, roundtrip, 1) != BS_RUNTIME_MEMORY_ERROR ||
        bs_guest_alloc(&memory, UINT32_MAX, 4, &address) != BS_RUNTIME_MEMORY_ERROR)
        return BS_RUNTIME_MEMORY_ERROR;
    report->native_value = bs_aot_probe();
    for (uint32_t i = 0; i < actual; ++i) report->byte_sum += roundtrip[i];
    report->bytes_read = actual;
    report->guest_bytes_used = memory.used;
    return BS_RUNTIME_OK;
}
