#pragma once
#include <stdint.h>
#include <sys/types.h>
typedef struct {
    pid_t pid, parent;
    uid_t user;
    uint64_t start, cpu, rss;
    int state;
} Sample;
typedef void (*Receive)(void *, Sample, const char *);
typedef void (*Detail)(void *, int, int64_t, const char *, const char *, const char *);
int snapshot(void *, Receive, int);
int identify(pid_t, Sample *);
int arguments(pid_t, void *, Detail);
int descriptors(pid_t, void *, Detail);
int threads(pid_t, void *, Detail);
double cpu_load(void);
double memory_load(void);
