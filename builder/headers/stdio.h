/* andrux: the system's own tmp, from the layout */
#undef P_tmpdir
#define P_tmpdir "@tmpdir@"

/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_BSD) || defined(__USE_GNU)
#define L_cuserid 20
char* _Nullable cuserid(char* _Nullable __buf);
int getw(FILE* _Nonnull __fp);
int putw(int __word, FILE* _Nonnull __fp);
/* gnulib's freading() asks for it; bits/struct_file.h shows the struct */
#define __sferror(p) (((p)->_flags & __SERR) != 0)
#endif

#if defined(__USE_GNU)
typedef ssize_t (*cookie_read_function_t)(void* __cookie, char* __buf, size_t __n);
typedef ssize_t (*cookie_write_function_t)(void* __cookie, const char* __buf, size_t __n);
typedef int (*cookie_seek_function_t)(void* __cookie, off64_t* __offset, int __whence);
typedef int (*cookie_close_function_t)(void* __cookie);
typedef struct {
  cookie_read_function_t read;
  cookie_write_function_t write;
  cookie_seek_function_t seek;
  cookie_close_function_t close;
} cookie_io_functions_t;
FILE* _Nullable fopencookie(void* _Nullable __cookie, const char* _Nonnull __mode, cookie_io_functions_t __io);
#endif
