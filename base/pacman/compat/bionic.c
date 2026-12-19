/* bionic.c: Linux's behaviour where bionic differs, below the
 * packages, so no package needs a patch for it; a placeholder name, linked
 * into static programs by --wrap, as the users' library is.
 *
 * faccessat: bionic refuses every flag with EINVAL, since the old system
 * call took none (bionic/libc/bionic/faccessat.cpp). Linux's C libraries
 * honour AT_SYMLINK_NOFOLLOW and AT_EACCESS, and the kernel does too since
 * 5.8 through faccessat2. So a call with flags goes to faccessat2; on an
 * older kernel, AT_SYMLINK_NOFOLLOW is answered as glibc did before
 * faccessat2: a path that is no symbolic link is checked by the old call,
 * and a link itself is always accessible, as Linux gives links mode 0777.
 * AT_EACCESS differs from the plain call only when the effective ids differ
 * from the real ones; then, on an old kernel, it stays EINVAL. */
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>

int __real_faccessat(int dirfd, const char *path, int mode, int flags);

int __wrap_faccessat(int dirfd, const char *path, int mode, int flags)
{
	if (flags == 0)
		return __real_faccessat(dirfd, path, mode, 0);
	long r = syscall(__NR_faccessat2, dirfd, path, mode, flags);
	if (r == 0 || errno != ENOSYS)
		return (int)r;
	if ((flags & AT_EACCESS) && (geteuid() != getuid() || getegid() != getgid())) {
		errno = EINVAL;
		return -1;
	}
	if (flags & ~(AT_EACCESS | AT_SYMLINK_NOFOLLOW)) {
		errno = EINVAL;
		return -1;
	}
	if (flags & AT_SYMLINK_NOFOLLOW) {
		struct stat st;
		if (fstatat(dirfd, path, &st, AT_SYMLINK_NOFOLLOW) != 0)
			return -1;
		if (S_ISLNK(st.st_mode))
			return 0;
	}
	return __real_faccessat(dirfd, path, mode, 0);
}
