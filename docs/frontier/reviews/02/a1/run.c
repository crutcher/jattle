/* run CPU OUT ERR PROGRAM [ARG...]: runs PROGRAM pinned to CPU, its stdout and stderr to OUT and ERR,
   and prints "wall_s user_s sys_s maxrss_kb status" for that process alone (wait4, to the microsecond).
   It forks from a process of about 1 MB, so the peak memory is the program's own. */
#define _GNU_SOURCE
#include <fcntl.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

int main(int argc, char **argv) {
    if (argc < 5) return 2;
    cpu_set_t set;
    CPU_ZERO(&set);
    CPU_SET(atoi(argv[1]), &set);
    if (sched_setaffinity(0, sizeof set, &set)) { perror("affinity"); return 2; }
    int out = open(argv[2], O_WRONLY | O_CREAT | O_TRUNC, 0644);
    int err = open(argv[3], O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (out < 0 || err < 0) { perror("open"); return 2; }
    struct timespec a, b;
    clock_gettime(CLOCK_MONOTONIC, &a);
    pid_t pid = fork();
    if (pid < 0) { perror("fork"); return 2; }
    if (pid == 0) {
        dup2(out, 1);
        dup2(err, 2);
        execv(argv[4], argv + 4);
        perror("exec");
        _exit(127);
    }
    int status;
    struct rusage u;
    if (wait4(pid, &status, 0, &u) != pid) { perror("wait4"); return 2; }
    clock_gettime(CLOCK_MONOTONIC, &b);
    printf("%.6f %.6f %.6f %ld %d\n", (b.tv_sec - a.tv_sec) + (b.tv_nsec - a.tv_nsec) / 1e9,
           u.ru_utime.tv_sec + u.ru_utime.tv_usec / 1e6, u.ru_stime.tv_sec + u.ru_stime.tv_usec / 1e6, u.ru_maxrss,
           WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status));
    return 0;
}
