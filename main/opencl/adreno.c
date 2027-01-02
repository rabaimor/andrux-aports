/*
 * adreno.c: the phone's own OpenCL driver for Adreno, as the loader wants one.
 *
 * Android's linker keeps programs under /data away from the maker's libraries
 * in /vendor. Its own system programs open a driver there through a door made
 * for it, android_load_sphal_library (libvndksupport, since Android 8); so does
 * this library. The loader asks a driver for one function by name and for all
 * others through it, so that one is all there is to hand on.
 *
 * It opens libOpenCL_adreno.so, the driver itself: libOpenCL.so beside it is a
 * loader again, and two loaders wait for each other without end.
 */
#include <dlfcn.h>
#include <pthread.h>
#include <stddef.h>
#include <unistd.h>

typedef void *ask(const char *);
static ask *driver;

static void find(void)
{
	void *(*load)(const char *, int) = NULL;
	void *h;

	if (access(DRIVER, R_OK) != 0)
		return; /* a phone with another GPU */
	if ((h = dlopen("libvndksupport.so", RTLD_NOW)))
		load = (void *(*)(const char *, int))dlsym(h, "android_load_sphal_library");
	h = load ? load(DRIVER, RTLD_NOW | RTLD_LOCAL) : dlopen(DRIVER, RTLD_NOW | RTLD_LOCAL);
	if (h)
		driver = (ask *)dlsym(h, "clGetExtensionFunctionAddress");
}

__attribute__((visibility("default")))
void *clGetExtensionFunctionAddress(const char *name)
{
	static pthread_once_t once = PTHREAD_ONCE_INIT;

	pthread_once(&once, find);
	return driver ? driver(name) : NULL;
}
