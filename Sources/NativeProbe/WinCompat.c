#include "WinCompat.h"
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define MAX_FILES 64
#define MAX_PATH_BYTES 512
#define MAX_READ_BYTES 1048576u
#define MAX_ARENA_BYTES (16u * 1024u * 1024u)

typedef struct {
    uint32_t handle;
    uint64_t size, cursor;
    char path[MAX_PATH_BYTES];
} bs_win_file;
struct bs_win_context {
    void *user;
    bs_size_callback size;
    bs_read_callback read;
    uint32_t error, next;
    bs_guest_memory memory;
    uint64_t start_ms;
    bs_win_file files[MAX_FILES];
};
static uint64_t monotonic_ms(void) {
    struct timespec value;
    if (clock_gettime(CLOCK_MONOTONIC, &value) != 0) return 0;
    return (uint64_t)value.tv_sec * 1000 + (uint64_t)value.tv_nsec / 1000000;
}
static int32_t fail(bs_win_context *ctx, uint32_t code) {
    if (ctx) ctx->error = code;
    return -1;
}
static int32_t ok(bs_win_context *ctx) { ctx->error = BS_WIN_OK; return 0; }
static bs_win_file *lookup(bs_win_context *ctx, uint32_t handle) {
    if (!ctx || !handle) return NULL;
    for (unsigned i=0; i<MAX_FILES; ++i)
        if (ctx->files[i].handle == handle) return &ctx->files[i];
    return NULL;
}
static int valid_path(const char *path) {
    if (!path) return 0;
    size_t n = strnlen(path, MAX_PATH_BYTES);
    if (!n || n >= MAX_PATH_BYTES || path[0]=='/' || path[0]=='\\') return 0;
    size_t start=0, components=0;
    for (size_t i=0; i<=n; ++i) {
        if (path[i]==':') return 0;
        if (i==n || path[i]=='/' || path[i]=='\\') {
            size_t len=i-start;
            if (!len || (len==1 && path[start]=='.') ||
                (len==2 && path[start]=='.' && path[start+1]=='.')) return 0;
            ++components; start=i+1;
        }
    }
    return components >= 2;
}
bs_win_context *bs_win_create(void *user, bs_size_callback size, bs_read_callback read, uint32_t capacity) {
    if (!size || !read || capacity<4 || capacity>MAX_ARENA_BYTES) return NULL;
    bs_win_context *ctx=calloc(1,sizeof(*ctx));
    if (!ctx) return NULL;
    uint8_t *bytes=malloc(capacity);
    if (!bytes || bs_guest_init(&ctx->memory,bytes,capacity)) { free(bytes); free(ctx); return NULL; }
    ctx->user=user; ctx->size=size; ctx->read=read; ctx->next=1; ctx->start_ms=monotonic_ms();
    return ctx;
}
void bs_win_destroy(bs_win_context *ctx) {
    if (ctx) { free(ctx->memory.bytes); free(ctx); }
}
uint32_t bs_win_last_error(const bs_win_context *ctx) { return ctx ? ctx->error : BS_WIN_INVALID_PARAMETER; }
uint32_t bs_win_open(bs_win_context *ctx, const char *path) {
    if (!ctx || !valid_path(path)) { fail(ctx,BS_WIN_INVALID_PARAMETER); return 0; }
    unsigned slot=0;
    while (slot<MAX_FILES && ctx->files[slot].handle) ++slot;
    if (slot==MAX_FILES || ctx->next==UINT32_MAX) { fail(ctx,BS_WIN_TOO_MANY_OPEN_FILES); return 0; }
    uint64_t size=0;
    if (ctx->size(ctx->user,path,&size)!=0) { fail(ctx,BS_WIN_FILE_NOT_FOUND); return 0; }
    bs_win_file *f=&ctx->files[slot];
    f->handle=ctx->next++; f->size=size; f->cursor=0;
    memcpy(f->path,path,strlen(path)+1);
    ok(ctx); return f->handle;
}
int32_t bs_win_close(bs_win_context *ctx, uint32_t handle) {
    bs_win_file *f=lookup(ctx,handle);
    if (!f) return fail(ctx,BS_WIN_INVALID_HANDLE);
    memset(f,0,sizeof(*f)); return ok(ctx);
}
int32_t bs_win_size(bs_win_context *ctx, uint32_t handle, uint64_t *size) {
    bs_win_file *f=lookup(ctx,handle);
    if (!f) return fail(ctx,BS_WIN_INVALID_HANDLE);
    if (!size) return fail(ctx,BS_WIN_INVALID_PARAMETER);
    *size=f->size; return ok(ctx);
}
int32_t bs_win_seek(bs_win_context *ctx, uint32_t handle, int64_t delta, uint32_t origin, uint64_t *position) {
    bs_win_file *f=lookup(ctx,handle);
    if (!f) return fail(ctx,BS_WIN_INVALID_HANDLE);
    if (!position || origin>2) return fail(ctx,BS_WIN_INVALID_PARAMETER);
    uint64_t base=origin==0?0:origin==1?f->cursor:f->size;
    uint64_t target;
    if (delta<0) {
        uint64_t magnitude=(uint64_t)(-(delta+1))+1;
        if (magnitude>base) return fail(ctx,BS_WIN_INVALID_PARAMETER);
        target=base-magnitude;
    } else {
        if ((uint64_t)delta>f->size-base) return fail(ctx,BS_WIN_INVALID_PARAMETER);
        target=base+(uint64_t)delta;
    }
    f->cursor=target; *position=target; return ok(ctx);
}
int32_t bs_win_read(bs_win_context *ctx, uint32_t handle, uint8_t *dest, uint32_t count, uint32_t *actual) {
    if (actual) *actual=0;
    bs_win_file *f=lookup(ctx,handle);
    if (!f) return fail(ctx,BS_WIN_INVALID_HANDLE);
    if (!actual || (!dest && count) || count>MAX_READ_BYTES) return fail(ctx,BS_WIN_INVALID_PARAMETER);
    uint64_t remaining=f->size-f->cursor;
    uint32_t requested=remaining<count?(uint32_t)remaining:count;
    if (!requested) return ok(ctx);
    uint32_t got=0;
    if (ctx->read(ctx->user,f->path,f->cursor,dest,requested,&got)!=0 || got!=requested)
        return fail(ctx,BS_WIN_READ_FAULT);
    f->cursor+=got; *actual=got; return ok(ctx);
}
uint32_t bs_win_alloc(bs_win_context *ctx, uint32_t bytes, uint32_t alignment) {
    uint32_t address=0;
    if (!ctx || bs_guest_alloc(&ctx->memory,bytes,alignment,&address)) { fail(ctx,BS_WIN_NOT_ENOUGH_MEMORY); return 0; }
    ok(ctx); return address;
}
int32_t bs_win_mem_read(bs_win_context *ctx,uint32_t address,void *output,uint32_t count) {
    if (!ctx || bs_guest_read(&ctx->memory,address,output,count)) return fail(ctx,BS_WIN_INVALID_PARAMETER);
    return ok(ctx);
}
int32_t bs_win_mem_write(bs_win_context *ctx,uint32_t address,const void *input,uint32_t count) {
    if (!ctx || bs_guest_write(&ctx->memory,address,input,count)) return fail(ctx,BS_WIN_INVALID_PARAMETER);
    return ok(ctx);
}
uint64_t bs_win_ticks_ms(bs_win_context *ctx) {
    if (!ctx) return 0;
    uint64_t now=monotonic_ms();
    return now>=ctx->start_ms?now-ctx->start_ms:0;
}

/* Original fixture, independent of proprietary game content. */
static int32_t fixture_size(void *user,const char *path,uint64_t *size) {
    (void)user;
    if (strcmp(path,"Content/probe.bin")) return -1;
    *size=5; return 0;
}
static int32_t fixture_read(void *user,const char *path,uint64_t offset,uint8_t *out,uint32_t capacity,uint32_t *actual) {
    (void)user;
    static const uint8_t bytes[]={1,2,3,4,5};
    if (strcmp(path,"Content/probe.bin") || offset>5 || capacity>5-offset) return -1;
    memcpy(out,bytes+offset,capacity); *actual=capacity; return 0;
}
uint32_t bs_win_fixture(void) {
    bs_win_context *ctx=bs_win_create(NULL,fixture_size,fixture_read,64);
    if (!ctx) return 0;
    uint32_t mask=0, actual=0;
    uint8_t out[5]={0}, value=91;
    uint64_t position=0,size=0;
    uint32_t a=bs_win_open(ctx,"Content/probe.bin"), b=bs_win_open(ctx,"Content/probe.bin");
    if (a && b && a!=b && !bs_win_size(ctx,a,&size) && size==5) mask|=1;
    if (!bs_win_read(ctx,a,out,2,&actual) && actual==2 && out[0]==1 && out[1]==2 &&
        !bs_win_read(ctx,b,out,1,&actual) && actual==1 && out[0]==1) mask|=2;
    if (!bs_win_seek(ctx,a,-1,2,&position) && position==4 &&
        !bs_win_read(ctx,a,out,5,&actual) && actual==1 && out[0]==5 &&
        !bs_win_read(ctx,a,out,5,&actual) && actual==0) mask|=4;
    if (bs_win_seek(ctx,a,INT64_MIN,0,&position)!=0 && bs_win_last_error(ctx)==BS_WIN_INVALID_PARAMETER) mask|=8;
    if (!bs_win_close(ctx,a) && bs_win_read(ctx,a,out,1,&actual)!=0 && bs_win_last_error(ctx)==BS_WIN_INVALID_HANDLE) mask|=16;
    if (!bs_win_open(ctx,"Content/../probe.bin") && bs_win_last_error(ctx)==BS_WIN_INVALID_PARAMETER &&
        !bs_win_open(ctx,"Content/missing.bin") && bs_win_last_error(ctx)==BS_WIN_FILE_NOT_FOUND) mask|=32;
    uint32_t address=bs_win_alloc(ctx,8,8);
    if (address && address%8==0 && !bs_win_mem_write(ctx,address,&value,1) &&
        !bs_win_mem_read(ctx,address,out,1) && out[0]==value &&
        bs_win_mem_read(ctx,UINT32_MAX,out,1)!=0 && !bs_win_alloc(ctx,UINT32_MAX,4)) mask|=64;
    uint64_t first=bs_win_ticks_ms(ctx), second=bs_win_ticks_ms(ctx);
    if (second>=first) mask|=128;
    bs_win_destroy(ctx); return mask;
}
