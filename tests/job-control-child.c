/* A real child acknowledges SIGCONT so the PTY test never guesses readiness. */
#define _POSIX_C_SOURCE 200809L
#include <signal.h>
#include <unistd.h>
static void continued(int signal_number) {
    (void)signal_number;
    const char message[] = "__JOB_CONTINUED__\n";
    (void)write(STDOUT_FILENO, message, sizeof(message)-1);
}
int main(void) {
    struct sigaction action = {0};
    action.sa_handler = continued;
    sigemptyset(&action.sa_mask);
    if (sigaction(SIGCONT, &action, 0) < 0) return 1;
    const char ready[] = "__JOB_READY__\n";
    (void)write(STDOUT_FILENO, ready, sizeof(ready)-1);
    for (;;) pause();
}
