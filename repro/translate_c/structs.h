#include <stdint.h>
#include <stdalign.h>

struct tcp_flags {
    uint16_t fin : 1, syn : 1, rst : 1, psh : 1, ack : 1, urg : 1, res : 10;
};

struct packet {
    uint32_t len;
    uint8_t data[];
};

struct with_union {
    int kind;
    union {
        struct { int x, y; };
        double d;
    };
};

struct __attribute__((packed)) wire_hdr {
    uint8_t type;
    uint32_t seq;
};

struct aligned_buf {
    alignas(64) char buf[64];
};

struct bitfield_mix {
    unsigned a : 3;
    int b : 5;
    unsigned long long c : 40;
    char name[8];
};

struct atomic_counter {
    _Atomic int refs;
};

#define FLAG(n) (1u << (n))
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#define READ_FIELD(p, f) ((p)->f)
#define VERSION_STR "1." "2"
#define ARR_LEN(a) (sizeof(a) / sizeof((a)[0]))

static inline int clamp(int v, int lo, int hi) { return v < lo ? lo : v > hi ? hi : v; }
