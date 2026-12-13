#define _DARWIN_C_SOURCE
#define _DEFAULT_SOURCE
#define _XOPEN_SOURCE 700
#include "pty.h"
#include <sys/ioctl.h>
#include <sys/wait.h>
#ifdef __APPLE__
#include <util.h>
#else
#include <pty.h>
#endif
#include <unistd.h>
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <stdio.h>
extern char **environ;
static int replaced(const char *s) {
    return !strncmp(s,"DYLD_LIBRARY_PATH=",18) || !strncmp(s,"CCLSH_GUI_HAD_DYLD=",19) || !strncmp(s,"CCLSH_GUI_ORIGINAL_DYLD=",24) || !strncmp(s,"TERM=",5) || !strncmp(s,"COLORTERM=",10) ||
           !strncmp(s,"TERM_PROGRAM=",13) || !strncmp(s,"SHELL=",6) ||
           !strncmp(s,"PATH=",5);
}
int cclsh_pty_spawn(const char *shell, const char *directory, int columns, int rows, pid_t *child) {
    if (columns < 2 || rows < 2 || columns > 10000 || rows > 10000) { errno=EINVAL; return -1; }
    size_t n=0; while (environ[n]) n++;
    char **env=calloc(n+10,sizeof(char *));
    if (!env) return -1;
    size_t count=0;
    for (size_t i=0;i<n;i++) if (!replaced(environ[i])) env[count++]=environ[i];
    env[count++]="TERM=xterm-256color";
    env[count++]="COLORTERM=truecolor";
    env[count++]="TERM_PROGRAM=CCLSH";
    char *shellvar=malloc(strlen(shell)+7);
    const char *home=getenv("HOME"), *path=getenv("PATH");
    if (!home) home=""; if (!path) path="/usr/bin:/bin:/usr/sbin:/sbin";
    size_t size=strlen(home)+strlen(path)+80;
    char *pathvar=malloc(size);
    if (!shellvar || !pathvar) { free(shellvar); free(pathvar); free(env); errno=ENOMEM; return -1; }
    snprintf(shellvar,strlen(shell)+7,"SHELL=%s",shell);
    snprintf(pathvar,size,"PATH=%s/.local/bin:/opt/homebrew/bin:/usr/local/bin:%s",home,path);
    env[count++]=shellvar; env[count++]=pathvar;
    char *dyld=NULL,*original_dyld=NULL;
#ifdef __APPLE__
    /* Supply bundled dylibs only to this child. Restore the original value in
       the Lisp entry point before it starts any user commands. */
    const char *previous=getenv("DYLD_LIBRARY_PATH");
    const char *slash=strrchr(shell,'/');
    if (asprintf(&dyld,"DYLD_LIBRARY_PATH=%.*s%s%s",(int)(slash?slash-shell:0),shell,previous?":":"",previous?previous:"")<0 ||
        asprintf(&original_dyld,"CCLSH_GUI_ORIGINAL_DYLD=%s",previous?previous:"")<0) {
        free(dyld);free(original_dyld);free(shellvar);free(pathvar);free(env);errno=ENOMEM;return -1;
    }
    env[count++]=dyld;env[count++]=original_dyld;
    env[count++]=previous?"CCLSH_GUI_HAD_DYLD=1":"CCLSH_GUI_HAD_DYLD=0";
#endif
    int errors[2];

    if (pipe(errors)<0) { free(dyld);free(original_dyld);free(shellvar);free(pathvar);free(env);return -1; }
    fcntl(errors[1],F_SETFD,FD_CLOEXEC);
    struct winsize ws={(unsigned short)rows,(unsigned short)columns,0,0};
    int master=-1;
    pid_t pid=forkpty(&master,NULL,NULL,&ws);
    if (pid==0) {
        close(errors[0]);
        if (chdir(directory)==0) {
            char *const argv[]={(char *)shell,NULL};
            execve(shell,argv,env);
        }
        int code=errno;
        (void)write(errors[1],&code,sizeof(code));
        _exit(127);
    }
    int saved=errno;
    close(errors[1]);
    free(dyld);free(original_dyld);free(shellvar);free(pathvar);free(env);
    if (pid<0) {close(errors[0]);errno=saved;return -1;}
    int code=0;ssize_t result;
    do {result=read(errors[0],&code,sizeof(code));} while (result<0 && errno==EINTR);
    close(errors[0]);
    if (result>0) {close(master);waitpid(pid,NULL,0);errno=code;return -1;}
    fcntl(master,F_SETFD,FD_CLOEXEC);
    fcntl(master,F_SETFL,fcntl(master,F_GETFL)|O_NONBLOCK);
    *child=pid;
    return master;
}
int cclsh_pty_resize(int fd,int columns,int rows) {
    if(columns<2 || rows<2 || columns>10000 || rows>10000){errno=EINVAL;return -1;}
    struct winsize ws={(unsigned short)rows,(unsigned short)columns,0,0};
    return ioctl(fd,TIOCSWINSZ,&ws);
}
int cclsh_pty_foreground(int fd) { return (int)tcgetpgrp(fd); }
