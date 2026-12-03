#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static long rss_mb(void) {
    long pages = 0, res = 0;
    FILE *f = fopen("/proc/self/statm", "r");
    if (!f) return -1;
    if (fscanf(f, "%ld %ld", &pages, &res) != 2) res = -1;
    fclose(f);
    return res * 4096 / (1 << 20);
}

int main(void) {
    const size_t total = (size_t)512 << 20;
    const size_t sizes[] = {16, 32, 64, 128, 256, 512, 1024, 2048};
    for (size_t s = 0; s < sizeof sizes / sizeof sizes[0]; s++) {
        size_t sz = sizes[s];
        size_t n = total / sz;
        void **p = malloc(n * sizeof *p);
        if (!p) { printf("phase %zu: ptr array malloc failed\n", sz); return 1; }
        for (size_t i = 0; i < n; i++) {
            p[i] = malloc(sz - 8);
            if (!p[i]) {
                printf("block %zu: malloc returned NULL after %zu MB,rss %ld MB\n", sz, i * sz >> 20, rss_mb());
                return 1;
            }
            memset(p[i], 1, sz - 8);
        }
        for (size_t i = 0; i < n; i++) free(p[i]);
        free(p);
        printf("block %4zu: allocated and freed 512 MB,rss after free %ld MB\n", sz, rss_mb());
    }
    puts("done");
    return 0;
}
