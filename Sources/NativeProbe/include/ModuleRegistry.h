#ifndef BS_MODULE_REGISTRY_H
#define BS_MODULE_REGISTRY_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Static adapter registry, not a PE loader. Single owner. Names and tables
   are copied; registered functions must be trusted, statically linked and
   use this uniform native ABI (not arbitrary Windows calling conventions). */
typedef struct bs_module_registry bs_module_registry;
typedef int32_t (*bs_module_proc)(void *context, uint32_t argument, uint32_t *result);
typedef struct {
    const char *name;
    uint16_t ordinal; /* 0 = no ordinal */
    bs_module_proc proc;
} bs_module_export;
enum { BS_MODULE_OK=0, BS_MODULE_INVALID=1, BS_MODULE_DUPLICATE=2,
       BS_MODULE_LIMIT=3, BS_MODULE_NOT_FOUND=4, BS_SYMBOL_NOT_FOUND=5,
       BS_MODULE_CALL_FAILED=6 };
bs_module_registry *bs_module_registry_create(void);
void bs_module_registry_destroy(bs_module_registry *registry);
int32_t bs_module_register(bs_module_registry *registry, const char *dll,
                           const bs_module_export *exports, uint32_t count);
int32_t bs_module_open(bs_module_registry *registry, const char *dll, uint32_t *handle);
int32_t bs_module_close(bs_module_registry *registry, uint32_t handle);
int32_t bs_module_call_name(bs_module_registry *registry, uint32_t handle, const char *symbol,
                            void *context, uint32_t argument, uint32_t *result);
int32_t bs_module_call_ordinal(bs_module_registry *registry, uint32_t handle, uint16_t ordinal,
                               void *context, uint32_t argument, uint32_t *result);
uint32_t bs_module_fixture(void);
#ifdef __cplusplus
}
#endif
#endif
