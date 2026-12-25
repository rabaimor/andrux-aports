/* no-shm.h: System V's shared memory on a kernel built without it, as Android's:
 * every call answers so, and a caller takes its other way. */
#pragma once
#include <errno.h>
#include <stddef.h>
#include <sys/ipc.h>
#include <linux/shm.h>
#include <unistd.h>
#ifndef SHMLBA
#define SHMLBA getpagesize()
#endif
struct shmid_ds;
static inline int shmget(key_t k, size_t n, int f) { (void)k; (void)n; (void)f; errno = ENOSYS; return -1; }
static inline void *shmat(int i, const void *a, int f) { (void)i; (void)a; (void)f; errno = ENOSYS; return (void *)-1; }
static inline int shmdt(const void *a) { (void)a; errno = ENOSYS; return -1; }
static inline int shmctl(int i, int c, struct shmid_ds *b) { (void)i; (void)c; (void)b; errno = ENOSYS; return -1; }
