/*
 * sys/sem.h: System V semaphores, for the static programs: the NDK's libc.a
 * has the calls, and this builder's headers leave them out, since Android's
 * kernel answers none of them. qemu only hands a guest's on.
 */
#pragma once
#include <sys/ipc.h>
#include <sys/types.h>
#include <linux/sem.h>
#include <time.h>
#define semid_ds semid64_ds
int semctl(int, int, int, ...);
int semget(key_t, int, int);
int semop(int, struct sembuf *, size_t);
int semtimedop(int, struct sembuf *, size_t, const struct timespec *);
