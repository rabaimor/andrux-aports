/* sys/msg.h: System V's message queues, for the static programs: as sem.h */
#pragma once
#include <sys/ipc.h>
#include <sys/types.h>
#include <linux/msg.h>
#define msqid_ds msqid64_ds
int msgctl(int, int, struct msqid_ds *);
int msgget(key_t, int);
ssize_t msgrcv(int, void *, size_t, long, int);
int msgsnd(int, const void *, size_t, int);
