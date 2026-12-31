/* andrux: patterns are matched by musl's matcher, in the compat library,
 * libbionic-compat: bionic's own flags, which it doesn't know and Linux's
 * header hasn't, are named to no program */
#undef REG_BASIC
#undef REG_NOSPEC
#undef REG_PEND
#undef REG_DUMP
#undef REG_GNU
#undef REG_ATOI
#undef REG_ITOA
#undef REG_STARTEND
#undef REG_TRACE
#undef REG_LARGE
#undef REG_BACKR
