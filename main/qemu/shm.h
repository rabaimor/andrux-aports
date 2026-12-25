/* sys/shm.h: System V shared memory, for the static programs: as sem.h */
#pragma once
#include <sys/ipc.h>
#include <sys/types.h>
#include <unistd.h>
#include <linux/shm.h>
#define shmid_ds shmid64_ds
#define SHMLBA getpagesize()
typedef unsigned long shmatt_t;
void *shmat(int, const void *, int);
int shmctl(int, int, struct shmid_ds *);
int shmdt(const void *);
int shmget(key_t, size_t, int);
