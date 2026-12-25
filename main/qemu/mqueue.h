/*
 * mqueue.h: the kernel's message queues, called directly, for qemu's programs
 * for one user, which hand a guest's calls on: bionic has no such header.
 * Where the kernel has none either, as Android's, each call says so.
 */
#ifndef QEMU_BIONIC_MQUEUE_H
#define QEMU_BIONIC_MQUEUE_H
#include <linux/mqueue.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <unistd.h>

typedef int mqd_t;

static inline mqd_t mq_open(const char *name, int flags, mode_t mode, struct mq_attr *attr)
{
	return syscall(__NR_mq_open, *name == '/' ? name + 1 : name, flags, mode, attr);
}
static inline int mq_unlink(const char *name)
{
	return syscall(__NR_mq_unlink, *name == '/' ? name + 1 : name);
}
static inline int mq_setattr(mqd_t q, const struct mq_attr *set, struct mq_attr *old)
{
	return syscall(__NR_mq_getsetattr, q, set, old);
}
static inline int mq_getattr(mqd_t q, struct mq_attr *attr)
{
	return mq_setattr(q, 0, attr);
}
#endif
