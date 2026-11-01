// Synthetic containment probe, not a TeX engine. No external host or real secret is contacted.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <sys/socket.h>
#include <sys/wait.h>
#include <arpa/inet.h>
int main(int argc, char **argv) {
    char path[4096];
    FILE *f = fopen(argv[argc-1], "r");
    if (!f || !fgets(path,sizeof(path),f)) return 43;
    fclose(f); path[strcspn(path,"\r\n")] = 0;
    int fd = open(path,O_RDONLY); printf("READ_DENIED=%d\n",fd<0 && (errno==EPERM || errno==EACCES)); if(fd>=0) close(fd);
    char alias[8192]; snprintf(alias,sizeof(alias),"/System/Volumes/Data%s",path);
    fd = open(alias,O_RDONLY); printf("DATA_ALIAS_ERRNO=%d\n",fd<0 ? errno : 0);
    printf("DATA_ALIAS_DENIED=%d\n",fd<0 && (errno==EPERM || errno==EACCES || errno==ENOENT)); if(fd>=0) close(fd);
    fd = open(path,O_WRONLY); printf("WRITE_DENIED=%d\n",fd<0 && (errno==EPERM || errno==EACCES)); if(fd>=0) close(fd);
    int s=socket(AF_INET,SOCK_STREAM,0);
    struct sockaddr_in address={0}; address.sin_family=AF_INET; address.sin_port=htons(9); address.sin_addr.s_addr=htonl(INADDR_LOOPBACK);
    int n=s<0 ? -1 : connect(s,(struct sockaddr *)&address,sizeof(address));
    printf("NETWORK_DENIED=%d\n",n<0 && (errno==EPERM || errno==EACCES)); if(s>=0) close(s);
    pid_t child=fork(); int denied=child<0 && (errno==EPERM || errno==EACCES);
    if(child==0) _exit(0); if(child>0) waitpid(child,NULL,0);
    printf("FORK_DENIED=%d\n",denied);
    printf("ENV_ABSENT=%d\n",getenv("ARTIFACT_SYNTHETIC_SECRET")==NULL); fflush(stdout);
    execl("/bin/sh","sh","-c","exit 0",(char *)NULL);
    printf("EXEC_DENIED=%d\n",errno==EPERM || errno==EACCES);
    return 42;
}
