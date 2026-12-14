/* Verify that a native terminal child inherits PATH byte-for-byte. */
#define _DARWIN_C_SOURCE
#define _DEFAULT_SOURCE
#define _XOPEN_SOURCE 700
#include "../terminal/pty.h"
#include <sys/wait.h>
#include <poll.h>
#include <unistd.h>
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
int main(int argc, char **argv) {
    (void)argc;
    if (getenv("CCLSH_PTY_PATH_CHILD")) {
        printf("__PATH__%s__END__\n",getenv("PATH") ? getenv("PATH") : "<unset>");
        return 0;
    }
    char executable[PATH_MAX];
    if (!realpath(argv[0],executable)) {perror("realpath");return 1;}
    const char *paths[]={"/first directory:/second/bin:","",NULL};
    for (size_t i=0;i<sizeof(paths)/sizeof(paths[0]);i++) {
        if(paths[i])setenv("PATH",paths[i],1);else unsetenv("PATH");
        setenv("CCLSH_PTY_PATH_CHILD","1",1);
        pid_t child=0;int fd=cclsh_pty_spawn(executable,"/",80,24,&child);
        if(fd<0){perror("spawn");return 1;}
        char text[4096]={0},expected[4096];size_t used=0;
        snprintf(expected,sizeof(expected),"__PATH__%s__END__",paths[i]?paths[i]:"<unset>");
        time_t deadline=time(NULL)+10;int found=0;
        while(time(NULL)<deadline && used<sizeof(text)-1) {
            struct pollfd p={fd,POLLIN,0};
            if(poll(&p,1,100)<0 && errno!=EINTR)break;
            ssize_t n=read(fd,text+used,sizeof(text)-used-1);
            if(n>0){used+=(size_t)n;text[used]=0;if(strstr(text,expected)){found=1;break;}}
            else if(n==0 || (n<0 && errno!=EINTR && errno!=EAGAIN))break;
        }
        if(!found){close(fd);kill(child,SIGKILL);waitpid(child,NULL,0);fprintf(stderr,"FAIL inherited PATH: %s\n",text);return 1;}
        int status=0;if(waitpid(child,&status,0)!=child || !WIFEXITED(status) || WEXITSTATUS(status)){close(fd);return 1;}
        close(fd);
    }
    puts("PASS: native terminal preserves inherited PATH, including spaces, empty and unset values");
    return 0;
}
