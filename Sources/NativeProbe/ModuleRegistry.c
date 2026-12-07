#include "ModuleRegistry.h"
#include <stdlib.h>
#include <string.h>

#define MODULE_LIMIT 32u
#define EXPORT_LIMIT 128u
#define DLL_LENGTH 96u
#define SYMBOL_LENGTH 128u

typedef struct {
    char name[SYMBOL_LENGTH];
    uint16_t ordinal;
    bs_module_proc proc;
} stored_export;
typedef struct {
    char name[DLL_LENGTH];
    uint32_t refs, count;
    stored_export exports[EXPORT_LIMIT];
} stored_module;
struct bs_module_registry {
    uint32_t count;
    stored_module modules[MODULE_LIMIT];
};
static int dll_key(const char *name, char key[DLL_LENGTH]) {
    if (!name) return 0;
    size_t n = strnlen(name, DLL_LENGTH);
    if (!n || n >= DLL_LENGTH) return 0;
    for (size_t i=0; i<n; ++i) {
        unsigned char c=(unsigned char)name[i];
        if (c>='A' && c<='Z') c=(unsigned char)(c-'A'+'a');
        if (!((c>='a'&&c<='z')||(c>='0'&&c<='9')||c=='_'||c=='-'||c=='.')) return 0;
        key[i]=(char)c;
    }
    key[n]=0;
    if (strstr(key,"..") || key[0]=='.') return 0;
    if (n<4 || strcmp(key+n-4,".dll")) {
        if (n+4>=DLL_LENGTH) return 0;
        memcpy(key+n,".dll",5);
    }
    return 1;
}
static int symbol_valid(const char *name) {
    if (!name) return 0;
    size_t n=strnlen(name,SYMBOL_LENGTH);
    if (!n || n>=SYMBOL_LENGTH) return 0;
    for (size_t i=0;i<n;++i) {
        unsigned char c=(unsigned char)name[i];
        if (c<33 || c>126) return 0;
    }
    return 1;
}
bs_module_registry *bs_module_registry_create(void) { return calloc(1,sizeof(bs_module_registry)); }
void bs_module_registry_destroy(bs_module_registry *r) { free(r); }
int32_t bs_module_register(bs_module_registry *r,const char *dll,const bs_module_export *exports,uint32_t count) {
    char key[DLL_LENGTH];
    if (!r || !dll_key(dll,key) || !exports || !count) return BS_MODULE_INVALID;
    if (count>EXPORT_LIMIT || r->count>=MODULE_LIMIT) return BS_MODULE_LIMIT;
    for (uint32_t i=0;i<r->count;++i)
        if (!strcmp(r->modules[i].name,key)) return BS_MODULE_DUPLICATE;
    for (uint32_t i=0;i<count;++i) {
        const bs_module_export *e=&exports[i];
        if (!e->proc || (e->name && !symbol_valid(e->name)) || (!e->name && !e->ordinal)) return BS_MODULE_INVALID;
        for (uint32_t j=0;j<i;++j)
            if ((e->ordinal && e->ordinal==exports[j].ordinal) ||
                (e->name && exports[j].name && !strcmp(e->name,exports[j].name))) return BS_MODULE_DUPLICATE;
    }
    stored_module *m=&r->modules[r->count];
    strcpy(m->name,key);
    m->count=count;
    for (uint32_t i=0;i<count;++i) {
        if (exports[i].name) strcpy(m->exports[i].name,exports[i].name);
        m->exports[i].ordinal=exports[i].ordinal;
        m->exports[i].proc=exports[i].proc;
    }
    ++r->count;
    return BS_MODULE_OK;
}
int32_t bs_module_open(bs_module_registry *r,const char *dll,uint32_t *handle) {
    if (handle) *handle=0;
    char key[DLL_LENGTH];
    if (!r || !handle || !dll_key(dll,key)) return BS_MODULE_INVALID;
    for (uint32_t i=0;i<r->count;++i) {
        stored_module *m=&r->modules[i];
        if (!strcmp(m->name,key)) {
            if (m->refs==UINT32_MAX) return BS_MODULE_LIMIT;
            ++m->refs; *handle=i+1; return BS_MODULE_OK;
        }
    }
    return BS_MODULE_NOT_FOUND;
}
static stored_module *active(bs_module_registry *r,uint32_t h) {
    if (!r || !h || h>r->count || !r->modules[h-1].refs) return NULL;
    return &r->modules[h-1];
}
int32_t bs_module_close(bs_module_registry *r,uint32_t h) {
    stored_module *m=active(r,h);
    if (!m) return BS_MODULE_NOT_FOUND;
    --m->refs;
    return BS_MODULE_OK;
}
static int32_t call(stored_export *e,void *context,uint32_t argument,uint32_t *result) {
    uint32_t value=0;
    if (e->proc(context,argument,&value)!=0) return BS_MODULE_CALL_FAILED;
    *result=value;
    return BS_MODULE_OK;
}
int32_t bs_module_call_name(bs_module_registry *r,uint32_t h,const char *symbol,void *ctx,uint32_t arg,uint32_t *result) {
    if (result) *result=0;
    if (!result || !symbol_valid(symbol)) return BS_MODULE_INVALID;
    stored_module *m=active(r,h);
    if (!m) return BS_MODULE_NOT_FOUND;
    for (uint32_t i=0;i<m->count;++i)
        if (!strcmp(m->exports[i].name,symbol)) return call(&m->exports[i],ctx,arg,result);
    return BS_SYMBOL_NOT_FOUND;
}
int32_t bs_module_call_ordinal(bs_module_registry *r,uint32_t h,uint16_t ordinal,void *ctx,uint32_t arg,uint32_t *result) {
    if (result) *result=0;
    if (!result || !ordinal) return BS_MODULE_INVALID;
    stored_module *m=active(r,h);
    if (!m) return BS_MODULE_NOT_FOUND;
    for (uint32_t i=0;i<m->count;++i)
        if (m->exports[i].ordinal==ordinal) return call(&m->exports[i],ctx,arg,result);
    return BS_SYMBOL_NOT_FOUND;
}
static int32_t plus(void *ctx,uint32_t arg,uint32_t *out) {
    (void)ctx; *out=arg+7; return 0;
}
static int32_t reject(void *ctx,uint32_t arg,uint32_t *out) {
    (void)ctx; (void)arg; *out=999; return -1;
}
uint32_t bs_module_fixture(void) {
    bs_module_registry *r=bs_module_registry_create();
    if (!r) return 0;
    const bs_module_export exports[]={{"AddSeven",7,plus},{NULL,9,plus},{"Reject",10,reject}};
    const bs_module_export dup[]={{"Same",1,plus},{"Same",2,plus}};
    uint32_t mask=0,h=0,h2=0,v=0;
    if (!bs_module_register(r,"fixture.dll",exports,3) &&
        bs_module_register(r,"FIXTURE",exports,3)==BS_MODULE_DUPLICATE &&
        bs_module_register(r,"duplicate",dup,2)==BS_MODULE_DUPLICATE) mask|=1;
    if (!bs_module_open(r,"FIXTURE",&h) && h &&
        !bs_module_open(r,"fixture.DLL",&h2) && h2==h) mask|=2;
    if (!bs_module_call_name(r,h,"AddSeven",NULL,35,&v) && v==42 &&
        bs_module_call_name(r,h,"addseven",NULL,35,&v)==BS_SYMBOL_NOT_FOUND) mask|=4;
    if (!bs_module_call_ordinal(r,h,9,NULL,1,&v) && v==8 &&
        bs_module_call_ordinal(r,h,8,NULL,1,&v)==BS_SYMBOL_NOT_FOUND) mask|=8;
    if (!bs_module_close(r,h) && !bs_module_call_ordinal(r,h,7,NULL,1,&v) &&
        !bs_module_close(r,h2) && bs_module_call_name(r,h,"AddSeven",NULL,1,&v)==BS_MODULE_NOT_FOUND) mask|=16;
    if (bs_module_open(r,"missing.dll",&h2)==BS_MODULE_NOT_FOUND && !h2 &&
        bs_module_open(r,"../fixture.dll",&h2)==BS_MODULE_INVALID) mask|=32;
    if (!bs_module_open(r,"fixture",&h) &&
        bs_module_call_name(r,h,"Reject",NULL,1,&v)==BS_MODULE_CALL_FAILED && v==0) mask|=64;
    if (bs_module_register(r,"invalid",exports,EXPORT_LIMIT+1)==BS_MODULE_LIMIT &&
        bs_module_call_ordinal(r,h,0,NULL,1,&v)==BS_MODULE_INVALID) mask|=128;
    bs_module_registry_destroy(r); return mask;
}
