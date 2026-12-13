#ifndef CCLSH_PTY_H
#define CCLSH_PTY_H
#include <sys/types.h>
int cclsh_pty_spawn(const char *shell, const char *directory, int columns, int rows, pid_t *child);
int cclsh_pty_resize(int descriptor, int columns, int rows);
int cclsh_pty_foreground(int descriptor);
#endif
