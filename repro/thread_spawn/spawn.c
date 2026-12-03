#include <pthread.h>
#include <stdio.h>
#include <time.h>
static void *work(void *p) { ++*(long *)p; return 0; }
int main(void) {
    enum { N = 20000 };
    long x = 0;
    struct timespec a, b;
    clock_gettime(CLOCK_MONOTONIC, &a);
    for (int i = 0; i < N; i++) {
        pthread_t t;
        pthread_create(&t, 0, work, &x);
        pthread_join(t, 0);
    }
    clock_gettime(CLOCK_MONOTONIC, &b);
    printf("%.0f ns per spawn+join,x=%ld\n", ((b.tv_sec - a.tv_sec) * 1e9 + (b.tv_nsec - a.tv_nsec)) / N, x);
}
