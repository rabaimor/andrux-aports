/* andrux: the compat library's, libbionic-compat, at every level, for the
 * sake of TCSAFLUSH; bits/termios_inlines.h has none */
int tcsetattr(int __fd, int __optional_actions, const struct termios* _Nonnull __t);
