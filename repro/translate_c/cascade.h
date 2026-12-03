#include <stdint.h>
#include <netinet/ip.h>
#include <netinet/tcp.h>

struct tcp_flags { uint16_t fin : 1, syn : 1, res : 14; };

struct conn {
    int fd;
    struct tcp_flags flags;
    uint64_t bytes;
};

struct server {
    struct conn conns[16];
    int count;
};

int conn_send(struct conn *c, const void *buf, int len);
struct tcp_flags get_flags(int fd);
