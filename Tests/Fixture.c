// Independent three-level family. Every member has a finite lifetime even on test failure.
#include <signal.h>
#include <unistd.h>
#include <stdlib.h>
#include <stdio.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <fcntl.h>

int main(int argc, char **argv) {
    int test = open("/dev/null", O_RDONLY);
    struct sockaddr_in address = {.sin_family=AF_INET, .sin_addr.s_addr=htonl(INADDR_LOOPBACK)};
    int server = socket(AF_INET,SOCK_STREAM,0);
    if (test<0 || server<0 || bind(server,(void*)&address,sizeof(address)) || listen(server,1)) return 1;
    if(fork()==0) {
        if(fork()==0 && argc>1) signal(SIGTERM, SIG_IGN);
    }
    alarm(60);
    for(;;) pause();
}
