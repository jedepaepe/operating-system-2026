#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

/*
 * This program demonstrates the use of pthreads in C. It creates three threads that print lowercase letters, integers, and uppercase letters respectively.
 * Each thread runs indefinitely until it is canceled after 10 seconds. The threads are set to be cancelable and will check for cancellation points during their execution.
 */

/* Function to print lowercase letters from 'a' to 'z' in a loop */
static void *print_lowercase(void *arg)
{
    (void)arg;
    pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, NULL);
    pthread_setcanceltype(PTHREAD_CANCEL_DEFERRED, NULL);

    while (1)
    {
        for (char c = 'a'; c <= 'z'; c++)
        {
            printf("%c ", c);
            fflush(stdout);
            pthread_testcancel();
        }
    }
    return NULL;
}

/* Function to print integers starting from 0 in a loop */
static void *print_integers(void *arg)
{
    (void)arg;
    pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, NULL);
    pthread_setcanceltype(PTHREAD_CANCEL_DEFERRED, NULL);

    unsigned long long i = 0;
    while (1)
    {
        printf("[%llu] ", i++);
        fflush(stdout);
        pthread_testcancel();
    }
    return NULL;
}

/* Function to print uppercase letters from 'A' to 'Z' in a loop */
static void *print_uppercase(void *arg)
{
    (void)arg;
    pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, NULL);
    pthread_setcanceltype(PTHREAD_CANCEL_DEFERRED, NULL);

    while (1)
    {
        for (char c = 'A'; c <= 'Z'; c++)
        {
            printf("%c ", c);
            fflush(stdout);
            pthread_testcancel();
        }
    }
    return NULL;
}

/* Main function to create threads and manage their execution */
int main(void)
{
    pthread_t t_lower, t_int, t_upper;

    // Create threads for printing lowercase letters, integers, and uppercase letters
    if (pthread_create(&t_lower, NULL, print_lowercase, NULL) != 0 ||
        pthread_create(&t_int, NULL, print_integers, NULL) != 0 ||
        pthread_create(&t_upper, NULL, print_uppercase, NULL) != 0)
    {
        perror("pthread_create");
        return EXIT_FAILURE;
    }

    // Let the threads run for 10 seconds
    sleep(10);

    // Cancel the threads after 10 seconds
    pthread_cancel(t_lower);
    pthread_cancel(t_int);
    pthread_cancel(t_upper);

    // Wait for the threads to finish
    pthread_join(t_lower, NULL);
    pthread_join(t_int, NULL);
    pthread_join(t_upper, NULL);

    printf("\nThreads arretes apres 10 secondes.\n");
    return EXIT_SUCCESS;
}