/* Real terminal regression: input, child interruption, resizing and EOF. */
#define _DARWIN_C_SOURCE
#define _DEFAULT_SOURCE
#define _XOPEN_SOURCE 700
#include <sys/types.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#ifdef __APPLE__
#include <util.h>
#else
#include <pty.h>
#endif
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <errno.h>
#include <limits.h>
static pid_t child;
static int fd;
static char buffer[262144];
static size_t used;
static size_t consecutive_spaces;
static char home[] = "/tmp/cclsh-pty-home.XXXXXX";
static void cleanup_home(void) {
    char path[PATH_MAX];
    snprintf(path, sizeof(path), "%s/.cclshrc", home); unlink(path);
    snprintf(path, sizeof(path), "%s/.zshrc", home); unlink(path);
    snprintf(path, sizeof(path), "%s/.profile", home); unlink(path);
    snprintf(path, sizeof(path), "%s/cclsh/history", home); unlink(path);
    snprintf(path, sizeof(path), "%s/cclsh", home); rmdir(path);
    rmdir(home);
}
static void fail(const char *what) {
    fprintf(stderr, "FAIL PTY: %s\n%.*s\n", what, (int)used, buffer);
    if (child > 0) { kill(child, SIGKILL); waitpid(child, NULL, 0); }
    cleanup_home();
    exit(1);
}
static void send_text(const char *text) {
    size_t len = strlen(text), done = 0;
    while (done < len) {
        ssize_t n = write(fd, text + done, len - done);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) fail("write");
        done += (size_t)n;
    }
}
static void expect_texts(const char *text, const char *other) {
    time_t deadline = time(NULL) + 12;
    for (;;) {
        char *found;
        buffer[used] = 0;
        found = strstr(buffer, text);
        char *second = other ? strstr(buffer, other) : found;
        if (found && second) {
            size_t consumed = (size_t)(found - buffer) + strlen(text);
            size_t second_end = (size_t)(second - buffer) + (other ? strlen(other) : strlen(text));
            if (second_end > consumed) consumed = second_end;
            memmove(buffer, buffer + consumed, used - consumed);
            used -= consumed;
            return;
        }
        if (time(NULL) >= deadline) fail(text);
        struct pollfd p = {fd, POLLIN, 0};
        int rc = poll(&p, 1, 100);
        if (rc < 0 && errno == EINTR) continue;
        if (rc < 0) fail("poll");
        if (rc > 0) {
            ssize_t n = read(fd, buffer + used, sizeof(buffer) - used - 1);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) fail("unexpected terminal close");
            for (ssize_t i = 0; i < n; i++) {
                if (buffer[used + (size_t)i] == ' ') consecutive_spaces++;
                else consecutive_spaces = 0;
                if (consecutive_spaces > 200) fail("excessive padding scrolls output away");
            }
            used += (size_t)n;
            if (used == sizeof(buffer) - 1) fail("terminal output limit");
        }
    }
}
static void expect_text(const char *text) { expect_texts(text, NULL); }
/* Wait for the actual foreground job, rather than assuming it has started
   after a fixed sleep. Slow CI renderers may still be processing the input. */
static void wait_for_foreground_job(void) {
    for (int i=0;i<2000;i++) {
        pid_t foreground=tcgetpgrp(fd);
        if (foreground>0 && foreground!=child) return;
        struct timespec tick={0,10000000};nanosleep(&tick,NULL);
    }
    fail("command did not become the foreground job");
}
int main(int argc, char **argv) {
    struct winsize size = {24, 100, 0, 0};
    /* --configured-startup [SHELL] imports PATH from SHELL, as a user's
       ~/.cclshrc does; the default is zsh when present, else bash. */
    int configured = argc >= 3 && !strcmp(argv[2], "--configured-startup");
    if (argc != 2 && !(configured && argc <= 4)) return 2;
    if (!mkdtemp(home)) { perror("mkdtemp"); return 1; }
    if (configured) {
        char path[PATH_MAX];
        const char *shell = argc == 4 ? argv[3]
            : access("/bin/zsh", X_OK) == 0 ? "/bin/zsh" : "/bin/bash";
        /* Startup files of an interactive login zsh and bash. */
        const char *files[] = {".zshrc", ".profile"};
        for (int i = 0; i < 2; i++) {
            snprintf(path, sizeof(path), "%s/%s", home, files[i]);
            FILE *file = fopen(path, "w");
            if (!file) { perror("shell startup fixture"); return 1; }
            fputs("export PATH=\"$HOME/cclsh-imported-bin:$PATH\"\n", file);
            fclose(file);
        }
        snprintf(path, sizeof(path), "%s/.cclshrc", home);
        FILE *rc = fopen(path, "w");
        if (!rc) { perror("startup fixture"); return 1; }
        fprintf(rc, "(cclsh:inherit-path-from-shell \"%s\")\n", shell);
        fclose(rc);
    }
    child = forkpty(&fd, NULL, NULL, &size);
    if (child < 0) { perror("forkpty"); return 1; }
    if (!child) {
        setenv("HOME", home, 1);
        setenv("XDG_CONFIG_HOME", home, 1);
        setenv("TERM", "xterm-256color", 1);
        if (configured) unsetenv("CCLSH_SAFE"); else setenv("CCLSH_SAFE", "1", 1);
        execl(argv[1], argv[1], (char *)NULL);
        _exit(127);
    }
    expect_text("$");
    if (tcgetpgrp(fd) != child) fail("startup changed the terminal foreground owner");
    if (configured) {
        /* The PATH set by the shell's startup files reached CCLSH. */
        send_text("(format t \"~a~a~%\" \"PATH_\" (if (search \"cclsh-imported-bin\" (getenv \"PATH\")) \"IMPORTED\" \"MISSING\"))\r");
        expect_text("PATH_IMPORTED");
        expect_text("$");
    }
    send_text("(multiple-value-bind (r c) (cclsh::terminal-size) (format t \"__SIZE__~Dx~D~%\" r c) (values))\r");
    expect_text("__SIZE__24x100");
    expect_text("$");
    send_text("(+ 900000 2345)\r");
    expect_text("902345");
    expect_text("$");
    send_text("sleep 30\r");
    struct timespec pause = {0, 400000000};
    expect_text("\033]133;C\033\\");
    wait_for_foreground_job();
    send_text("\003");
    expect_text("$");
    /* A real terminal, not mocked job records: stop, list, resume and foreground. */
    send_text("sleep 30\r");
    expect_text("\033]133;C\033\\");wait_for_foreground_job();send_text("\032");
    expect_text("Stopped");expect_text("$");
    send_text("jobs -l\r");expect_text("Stopped");expect_text("$");
    send_text("bg\r");expect_text("$");
    send_text("jobs\r");expect_text("Running");expect_text("$");
    send_text("fg\r");expect_text("\033]133;C\033\\");wait_for_foreground_job();send_text("\003");expect_text("$");
    send_text("sleep 30 &\r");expect_text("$");
    send_text("(progn (defparameter *test-disown-group* (cclsh::job-process-group (first cclsh::*jobs*))) (values))\r");expect_text("$");
    send_text("disown\r");expect_text("$");
    send_text("(progn (assert (null cclsh::*jobs*)) (cclsh::process-group-kill *test-disown-group* 15) (format t \"~a~a~%\" \"NO_\" \"JOBS\") (values))\r");
    expect_text("NO_JOBS\r\n");expect_text("$");
    /* Foreground terminal input still works without an unsolicited startup SIGCONT. */
    send_text("cat\r");expect_text("\033]133;C\033\\");wait_for_foreground_job();
    send_text("tty-read-fixture\r");expect_text("tty-read-fixture\r\n");expect_text("tty-read-fixture\r\n");
    send_text("\004");expect_text("$");
    /* break and invoke-debugger report and keep the interactive shell alive. */
    send_text("(break)\r");expect_text("cclsh: break");expect_text("$");
    send_text("(+ 800000 4321)\r");expect_text("804321");expect_text("$");
    /* A child acknowledges each CONT before we send another terminal stop. */
    char fixture[PATH_MAX], fixture_command[PATH_MAX+8];
    if (!realpath("build/job-control-child", fixture)) fail("job-control fixture");
    snprintf(fixture_command,sizeof(fixture_command),"\"%s\"\r",fixture);
    send_text(fixture_command);expect_text("__JOB_READY__\r\n");
    wait_for_foreground_job();send_text("\032");expect_text("Stopped");expect_text("$");
    send_text("kill -CONT %1\r");expect_texts("__JOB_CONTINUED__\r\n", "$");
    send_text("jobs\r");expect_text("Running");expect_text("$");
    send_text("fg\r");expect_text("__JOB_CONTINUED__\r\n");
    wait_for_foreground_job();send_text("\032");expect_text("Stopped");expect_text("$");
    /* One line, so no job report between kill and wait can retire the job. */
    send_text("(let* ((job (cclsh::job-find \"%1\")) "
              "(child (first (cclsh::job-processes job))) "
              "(before (multiple-value-list (cclsh::shell-process-status child))) "
              "(sent (kill \"%1\")) (status (wait \"%1\"))) "
              "(unless (= status 143) "
              "(format t \"kill=~s child before=~s after=~s~%\" sent before "
              "(multiple-value-list (cclsh::shell-process-status child)))) "
              "(format t \"st=~a~%\" status) (values))\r");
    expect_text("st=143");expect_text("$");
    /* Ctrl-C interrupts wait without killing the background job. */
    send_text("sleep 30 &\r");expect_text("$");
    send_text("wait\r");expect_text("\033]133;C\033\\");
    nanosleep(&pause, NULL);send_text("\003");
    expect_text("cclsh: interrupted");expect_text("$");
    send_text("jobs\r");expect_text("Running");expect_text("$");
    send_text("(progn (kill \"%1\") (wait \"%1\") (format t \"~a~a~%\" \"WAIT_\" (length cclsh::*jobs*)) (values))\r");
    expect_text("WAIT_0");expect_text("$");
    size.ws_col = 65; size.ws_row = 18;
    if (ioctl(fd, TIOCSWINSZ, &size) < 0) fail("resize");
    send_text("(multiple-value-bind (r c) (cclsh::terminal-size) (format t \"__RESIZED__~Dx~D~%\" r c) (values))\r");
    expect_text("__RESIZED__18x65");
    expect_text("$");
    send_text("(+ 700000 1234)\r");
    expect_text("701234");
    expect_text("$");
    nanosleep(&pause, NULL);
    send_text("\004");
    for (int i = 0; i < 100; i++) {
        int status;
        pid_t result = waitpid(child, &status, WNOHANG);
        if (result == child) {
            child = 0; close(fd);
            if (!WIFEXITED(status) || WEXITSTATUS(status)) fail("EOF exit status");
            if (configured) cleanup_home();
            else if (rmdir(home) < 0) fail("safe mode wrote files in isolated home");
            if (configured) puts("PASS configured PTY: PATH import keeps terminal ownership and input");
            puts("PASS: exact terminal geometry, bounded prompt padding, interactive input, Ctrl-C, Ctrl-Z, jobs/bg/fg/disown, break, kill, wait, resize and EOF");
            return 0;
        }
        /* Once the shell has closed the terminal, poll reports a hangup at
           once and read fails; wait out the rest of its exit instead of
           spending every remaining iteration in a few microseconds. */
        struct pollfd pending = {fd, POLLIN, 0};
        char drain[8192];
        if (poll(&pending, 1, 100) <= 0 || read(fd, drain, sizeof(drain)) <= 0) {
            struct timespec tick = {0, 100000000};
            nanosleep(&tick, NULL);
        }
    }
    fail("EOF did not exit");
    return 1;
}
