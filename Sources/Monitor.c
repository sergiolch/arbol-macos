#include "Monitor.h"
#include <sys/sysctl.h>
#include <sys/proc.h>
#include <libproc.h>
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <arpa/inet.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>

static Sample sample(const struct kinfo_proc *p) {
    struct timeval t=p->kp_proc.p_starttime;
    return (Sample){p->kp_proc.p_pid, p->kp_eproc.e_ppid, p->kp_eproc.e_ucred.cr_uid,
        (uint64_t)t.tv_sec*1000000+t.tv_usec, 0, 0, p->kp_proc.p_stat};
}

int identify(pid_t pid, Sample *s) {
    if (pid<1) return ESRCH;
    int mib[]={CTL_KERN,KERN_PROC,KERN_PROC_PID,pid};
    struct kinfo_proc info;
    size_t n=sizeof(info);
    if(sysctl(mib,4,&info,&n,NULL,0)) return errno;
    if(n!=sizeof(info)) return ESRCH;
    *s=sample(&info);
    return 0;
}

int snapshot(void *ctx, Receive receive, int metrics) {
    int mib[]={CTL_KERN,KERN_PROC,KERN_PROC_ALL,0};
    struct kinfo_proc *list=NULL;
    size_t size=0;
    for(int i=0;i<4;i++) {
        if(sysctl(mib,4,NULL,&size,NULL,0)) return errno;
        size+=128*sizeof(*list);
        list=malloc(size);
        if(!list) return ENOMEM;
        if(sysctl(mib,4,list,&size,NULL,0)==0) break;
        int err=errno;
        free(list); list=NULL;
        if(err!=ENOMEM) return err;
    }
    if(!list) return ENOMEM;
    mach_timebase_info_data_t scale;
    mach_timebase_info(&scale);
    for(size_t i=0;i<size/sizeof(*list);i++) {
        Sample s=sample(&list[i]);
        if(s.pid<1) continue;
        char name[256]={0};
        if(metrics) {
            proc_name(s.pid,name,sizeof(name)-1);
            // The kernel's process name is often truncated for long bundle names.
            if(strlen(name)>=30) {
                char path[PROC_PIDPATHINFO_MAXSIZE]={0};
                if(proc_pidpath(s.pid,path,sizeof(path))>0) {
                    const char *base=strrchr(path,'/');
                    if(base && strncmp(base+1,name,strlen(name))==0)
                        strlcpy(name,base+1,sizeof(name));
                }
            }
            struct proc_taskinfo ti;
            if(proc_pidinfo(s.pid,PROC_PIDTASKINFO,0,&ti,sizeof(ti))==sizeof(ti)) {
                s.cpu=(uint64_t)((ti.pti_total_user+ti.pti_total_system)*(double)scale.numer/scale.denom);
                s.rss=ti.pti_resident_size;
            }
        }
        receive(ctx,s,*name?name:list[i].kp_proc.p_comm);
    }
    free(list);
    return 0;
}

// KERN_PROCARGS2 contains the executable, padding, argv, then the environment.
// Stop at argc and never return environment entries.
int arguments(pid_t pid, void *ctx, Detail receive) {
    int mib[]={CTL_KERN,KERN_PROCARGS2,pid};
    size_t n=1024*1024;
    char *buf=malloc(n+1);
    if(!buf) return ENOMEM;
    if(sysctl(mib,3,buf,&n,NULL,0) || n<=sizeof(int)) {
        int err=errno;
        char path[PROC_PIDPATHINFO_MAXSIZE]={0};
        if(proc_pidpath(pid,path,sizeof(path))>0) receive(ctx,0,0,path,"","");
        free(buf); return err?err:EACCES;
    }
    buf[n]=0;
    int count;
    memcpy(&count,buf,sizeof(count));
    char *path=buf+sizeof(int), *end=buf+n, *p=path+strlen(path);
    receive(ctx,0,0,path,"","");
    while(p<end && !*p) p++;
    for(int i=0;i<count && p<end;i++){
        receive(ctx,1,i,p,"","");
        p+=strlen(p)+1;
    }
    free(buf);
    return 0;
}

static void endpoint(char *dest, int ipv4, const void *v4, const void *v6, int port) {
    char address[INET6_ADDRSTRLEN]={0};
    inet_ntop(ipv4?AF_INET:AF_INET6,ipv4?v4:v6,address,sizeof(address));
    snprintf(dest,80,ipv4?"%s:%d":"[%s]:%d",address,ntohs((uint16_t)port));
}

static void emit_socket(void *ctx, Detail receive, int fd, struct socket_info *s) {
    if(s->soi_kind!=SOCKINFO_TCP && s->soi_kind!=SOCKINFO_IN) return;
    int tcp=s->soi_kind==SOCKINFO_TCP;
    struct in_sockinfo *in=tcp?&s->soi_proto.pri_tcp.tcpsi_ini:&s->soi_proto.pri_in;
    int v4=in->insi_vflag & INI_IPV4;
    char local[80],remote[80];
    endpoint(local,v4,&in->insi_laddr.ina_46.i46a_addr4,&in->insi_laddr.ina_6,in->insi_lport);
    endpoint(remote,v4,&in->insi_faddr.ina_46.i46a_addr4,&in->insi_faddr.ina_6,in->insi_fport);
    static const char *states[]={"CLOSED","LISTEN","SYN_SENT","SYN_RCVD","ESTABLISHED","CLOSE_WAIT","FIN_WAIT_1","CLOSING","LAST_ACK","FIN_WAIT_2","TIME_WAIT"};
    int state=tcp?s->soi_proto.pri_tcp.tcpsi_state:-1;
    char protocol[48];
    snprintf(protocol,sizeof(protocol),"%s %s",tcp?"TCP":s->soi_protocol==IPPROTO_UDP?"UDP":"IP",
             state>=0 && state<11?states[state]:"");
    receive(ctx,3,fd,protocol,local,in->insi_fport?remote:"—");
}

int descriptors(pid_t pid, void *ctx, Detail receive) {
    errno=0;
    int size=proc_pidinfo(pid,PROC_PIDLISTFDS,0,NULL,0);
    if(size<=0 && errno) return errno;
    size+=64*sizeof(struct proc_fdinfo);
    struct proc_fdinfo *fds=malloc(size);
    if(!fds) return ENOMEM;
    errno=0;
    int n=proc_pidinfo(pid,PROC_PIDLISTFDS,0,fds,size);
    int error=n<=0?errno:0;
    for(int i=0;i<n/(int)sizeof(*fds);i++) {
        int fd=fds[i].proc_fd;
        if(fds[i].proc_fdtype==PROX_FDTYPE_VNODE) {
            struct vnode_fdinfowithpath v={0};
            if(proc_pidfdinfo(pid,fd,PROC_PIDFDVNODEPATHINFO,&v,sizeof(v))==sizeof(v))
                receive(ctx,2,fd,v.pvip.vip_path,"","");
            else if(errno==EPERM || errno==EACCES) error=errno;
        } else if(fds[i].proc_fdtype==PROX_FDTYPE_SOCKET) {
            struct socket_fdinfo info={0};
            if(proc_pidfdinfo(pid,fd,PROC_PIDFDSOCKETINFO,&info,sizeof(info))==sizeof(info))
                emit_socket(ctx,receive,fd,&info.psi);
            else if(errno==EPERM || errno==EACCES) error=errno;
        }
    }
    free(fds);
    return error;
}

int threads(pid_t pid, void *ctx, Detail receive) {
    int capacity=256, n=0;
    uint64_t *ids=NULL;
    do {
        free(ids);
        capacity*=2;
        ids=calloc(capacity,sizeof(*ids));
        if(!ids) return ENOMEM;
        errno=0;
        n=proc_pidinfo(pid,PROC_PIDLISTTHREADS,0,ids,capacity*sizeof(*ids));
    } while(n==capacity*(int)sizeof(*ids) && capacity<65536);
    int err=n<=0?errno:0;
    const char *states[]={"—","state.1","state.2","state.3","state.4","state.5"};
    for(int i=0;i<n/(int)sizeof(*ids);i++) {
        struct proc_threadinfo t={0};
        if(proc_pidinfo(pid,PROC_PIDTHREADINFO,ids[i],&t,sizeof(t))!=sizeof(t)){
            if(errno==EPERM || errno==EACCES) err=errno;
            continue;
        }
        char pri[20]; snprintf(pri,sizeof(pri),"%d",t.pth_curpri);
        t.pth_name[sizeof(t.pth_name)-1]=0;
        receive(ctx,4,ids[i],t.pth_name,states[t.pth_run_state>=1 && t.pth_run_state<=5?t.pth_run_state:0],pri);
    }
    free(ids);
    return err;
}

// Called serially by the sampling queue.
double cpu_load(void) {
    static host_cpu_load_info_data_t prev;
    host_cpu_load_info_data_t cur;
    mach_msg_type_number_t n=HOST_CPU_LOAD_INFO_COUNT;
    host_t h=mach_host_self();
    kern_return_t status=host_statistics(h,HOST_CPU_LOAD_INFO,(host_info_t)&cur,&n);
    mach_port_deallocate(mach_task_self(),h);
    if(status!=KERN_SUCCESS) return -1;
    double all=0, idle=cur.cpu_ticks[CPU_STATE_IDLE]-prev.cpu_ticks[CPU_STATE_IDLE];
    for(int i=0;i<CPU_STATE_MAX;i++) all+=cur.cpu_ticks[i]-prev.cpu_ticks[i];
    int first=!prev.cpu_ticks[CPU_STATE_IDLE];
    prev=cur;
    return first || all==0?0:100*(1-idle/all);
}

double memory_load(void) {
    vm_statistics64_data_t vm;
    mach_msg_type_number_t n=HOST_VM_INFO64_COUNT;
    host_t h=mach_host_self();
    kern_return_t status=host_statistics64(h,HOST_VM_INFO64,(host_info64_t)&vm,&n);
    mach_port_deallocate(mach_task_self(),h);
    uint64_t total=0;
    size_t size=sizeof(total);
    if(status!=KERN_SUCCESS || sysctlbyname("hw.memsize",&total,&size,NULL,0)) return -1;
    double pages=(double)vm.active_count+vm.wire_count+vm.compressor_page_count;
    return 100*pages*vm_page_size/total;
}
