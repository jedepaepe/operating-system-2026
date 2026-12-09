#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static void run_lowercase(void)
{
    while (1)
    {
        for (char c = 'a'; c <= 'z'; c++)
        {
            printf("%c ", c);
            fflush(stdout);
        }
    }
}

static void run_integers(void)
{
    unsigned long long i = 0;
    while (1)
    {
        printf("[%llu] ", i++);
        fflush(stdout);
    }
}

static void run_uppercase(void)
{
    while (1)
    {
        for (char c = 'A'; c <= 'Z'; c++)
        {
            printf("%c ", c);
            fflush(stdout);
        }
    }
}

int main(void)
{
    pid_t pids[3] = {-1, -1, -1};
    void (*tasks[3])(void) = {run_lowercase, run_integers, run_uppercase};

    for (int idx = 0; idx < 3; idx++)
    {
        pid_t pid = fork();
        if (pid < 0)
        {
            perror("fork");
            for (int k = 0; k < idx; k++)
            {
                if (pids[k] > 0)
                {
                    kill(pids[k], SIGTERM);
                    waitpid(pids[k], NULL, 0);
                }
            }
            return EXIT_FAILURE;
        }
        if (pid == 0)
        {
            tasks[idx]();
            _exit(EXIT_SUCCESS);
        }
        pids[idx] = pid;
    }

    sleep(10);

    for (int idx = 0; idx < 3; idx++)
    {
        kill(pids[idx], SIGTERM);
    }
    for (int idx = 0; idx < 3; idx++)
    {
        waitpid(pids[idx], NULL, 0);
    }

    printf("\nProcessus enfants arretes apres 10 secondes.\n");
    return EXIT_SUCCESS;
}