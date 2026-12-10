#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

/*
 * This program demonstrates the use of processes in C. It creates three processes that print lowercase letters, integers, and uppercase letters respectively.
 * Each process runs indefinitely until it is terminated after 10 seconds.
 *
 * ATTENTION : ce programme ne fonctionne pas correctement avec plus que 1 vCPU
 * à cause de contention sur le sdtout.
 * Si la VM a plusieurs vCPU, Il est recommandé de le lancer avec la commande : taskset -c 0 ./procs_demo
 */

/* Function to print lowercase letters from 'a' to 'z' in a loop */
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

/* Function to print integers starting from 0 in a loop */
static void run_integers(void)
{
    unsigned long long i = 0;
    while (1)
    {
        printf("[%llu] ", i++);
        fflush(stdout);
    }
}

/* Function to print uppercase letters from 'A' to 'Z' in a loop */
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

/* Main function to create processes and manage their execution */
int main(void)
{
    /* Array to hold the process IDs of the child processes */
    pid_t pids[3] = {-1, -1, -1};
    void (*tasks[3])(void) = {run_lowercase, run_integers, run_uppercase};

    /* Create child processes */
    for (int idx = 0; idx < 3; idx++)
    {
        pid_t pid = fork();
        /* Check for fork errors and handle them by terminating any already created child processes */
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
        /* If we are in the child process, execute the corresponding task */
        if (pid == 0)
        {
            tasks[idx]();
            _exit(EXIT_SUCCESS); // Exit child process after task completion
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