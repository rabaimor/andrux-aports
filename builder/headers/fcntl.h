/* andrux: given by the compat library, libbionic-compat */
#if defined(__USE_GNU)
#define MAX_HANDLE_SZ 128
struct file_handle {
  unsigned int handle_bytes;
  int handle_type;
  unsigned char f_handle[];
};
int name_to_handle_at(int __dir_fd, const char* _Nonnull __path, struct file_handle* _Nonnull __handle, int* _Nonnull __mount_id, int __flags);
int open_by_handle_at(int __mount_fd, struct file_handle* _Nonnull __handle, int __flags);
#endif
