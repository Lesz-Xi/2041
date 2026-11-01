// Trusted, standalone launcher/monitor. It never parses TeX or inherits an agent environment.
// The engine child receives Seatbelt before exec. The monitor owns its process group.
#include <libproc.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <signal.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <time.h>

static void limit(int kind, rlim_t value) {
    struct rlimit l = { value, value };
    if (setrlimit(kind, &l)) { perror("TeX resource limit"); _exit(70); }
}
static int stop(pid_t child, const char *reason) {
    fprintf(stderr, "\n2041: %s\n", reason);
    kill(child, SIGKILL);
    while (waitpid(child, NULL, 0) < 0 && errno == EINTR) {}
    return 71;
}
int main(int argc, char **argv) {
    // profile, input directory, output directory, engine, read-only cache, main filename
    if (argc != 7 || setpgid(0, 0)) return 64;
    pid_t host = getppid();
    // Seatbelt parameters must use physical paths (not macOS's /tmp -> /private/tmp alias).
    for (int i=1; i<7; i++) {
        char *physical = realpath(argv[i], NULL);
        if (!physical) return 65;
        argv[i] = physical;
    }
    char *engine = NULL, *input = NULL, *output = NULL, *cache = NULL;
    if (asprintf(&engine,"ENGINE=%s",argv[4]) < 0 || asprintf(&input,"INPUT=%s",argv[2]) < 0 ||
        asprintf(&output,"OUTPUT=%s",argv[3]) < 0 || asprintf(&cache,"CACHE=%s",argv[5]) < 0) return 70;
    pid_t child = fork();
    if (child < 0) return 70;
    if (child == 0) {
        int upper = getdtablesize();
        limit(RLIMIT_CPU, 30); limit(RLIMIT_FSIZE, 32*1024*1024);
        limit(RLIMIT_NOFILE, 64); limit(RLIMIT_CORE, 0);
        if (chdir(argv[2])) _exit(65);
        for (int fd=3; fd<upper; fd++) close(fd);
        execl("/usr/bin/sandbox-exec", "sandbox-exec", "-D", engine, "-D", input, "-D", output, "-D", cache,
              "-f", argv[1], argv[4], "--untrusted", "--only-cached", "--color", "never", "--keep-logs", "--outdir", argv[3], argv[6], (char *)NULL);
        perror("2041 TeX engine exec"); _exit(69);
    }
    struct timespec start; clock_gettime(CLOCK_MONOTONIC, &start);
    for (;;) {
        int status = 0;
        pid_t done = waitpid(child, &status, WNOHANG);
        if (done == child) return WIFEXITED(status) ? WEXITSTATUS(status) : 128+WTERMSIG(status);
        if (done < 0 && errno != EINTR) return stop(child, "Could not monitor compiler");
        if (getppid() != host) return stop(child, "Application exited during compilation");
        struct timespec now; clock_gettime(CLOCK_MONOTONIC, &now);
        if (now.tv_sec-start.tv_sec >= 45) return stop(child, "Compilation exceeded 45 seconds");
        struct rusage_info_v2 usage;
        if (proc_pid_rusage(child, RUSAGE_INFO_V2, (rusage_info_t *)&usage) != 0) {
            if (errno != ESRCH) return stop(child, "Compiler memory monitoring unavailable");
        } else if (usage.ri_resident_size > 512ULL*1024*1024)
            return stop(child, "Compiler exceeded the monitored 512 MiB RSS budget");
        usleep(50000);
    }
}
