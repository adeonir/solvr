#include "CrashSignals.h"

#include <fcntl.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach/mach.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

// The code that runs inside the signal handler can call only async-signal-safe functions, so it
// allocates nothing and uses only the state that crash_signals_start prepared.

#define MAX_MODULES 8
#define MAX_REPORTED_FRAMES 64
#define MAX_WALKED_FRAMES 1024
#define HEADER_SIZE 128
#define LINE_SIZE 128

// User addresses on macOS use 47 bits. The bits above can hold a pointer authentication code.
#define ADDRESS_MASK 0x00007fffffffffffULL

typedef struct {
    char name[64];
    uintptr_t base;
    unsigned long size;
} module_t;

typedef struct {
    int number;
    const char *name;
} crash_signal_t;

static const crash_signal_t crash_signals[] = {
    {SIGABRT, "SIGABRT"}, {SIGBUS, "SIGBUS"},   {SIGFPE, "SIGFPE"},
    {SIGILL, "SIGILL"},   {SIGSEGV, "SIGSEGV"}, {SIGTRAP, "SIGTRAP"},
};
#define SIGNAL_COUNT (sizeof(crash_signals) / sizeof(crash_signals[0]))

static module_t modules[MAX_MODULES];
static int module_count = 0;
static char record_path[PATH_MAX];
static char record_header[HEADER_SIZE];
static struct sigaction previous_actions[SIGNAL_COUNT];
static bool is_started = false;
static atomic_flag has_crashed = ATOMIC_FLAG_INIT;
static char alternate_stack[128 * 1024];

static const module_t *module_containing(uintptr_t address) {
    for (int index = 0; index < module_count; index++) {
        if (address >= modules[index].base && address - modules[index].base < modules[index].size) {
            return &modules[index];
        }
    }
    return NULL;
}

static void write_text(int file, const char *text) {
    size_t length = strlen(text);
    while (length > 0) {
        ssize_t written = write(file, text, length);
        if (written <= 0) {
            return;
        }
        text += written;
        length -= (size_t)written;
    }
}

static bool write_frame(int file, uintptr_t address) {
    const module_t *module = module_containing(address);
    if (module == NULL) {
        return false;
    }
    char line[LINE_SIZE];
    size_t start = sizeof(line) - 1;
    line[start] = '\0';
    line[--start] = '\n';
    uintptr_t offset = address - module->base;
    do {
        line[--start] = (char)('0' + offset % 10);
        offset /= 10;
    } while (offset > 0);
    line[--start] = ' ';
    size_t name_length = strlen(module->name);
    start -= name_length;
    memcpy(line + start, module->name, name_length);
    write_text(file, line + start);
    return true;
}

/// Reads through the kernel, because a corrupt frame pointer must not cause a second fault.
static bool read_frame(uintptr_t frame, uintptr_t values[2]) {
    vm_size_t size = 0;
    kern_return_t result = vm_read_overwrite(
        mach_task_self(), frame, 2 * sizeof(uintptr_t), (vm_address_t)values, &size);
    return result == KERN_SUCCESS && size == 2 * sizeof(uintptr_t);
}

static void write_stack(int file, const ucontext_t *context) {
#if defined(__arm64__)
    uintptr_t pc = arm_thread_state64_get_pc(context->uc_mcontext->__ss) & ADDRESS_MASK;
    uintptr_t caller = arm_thread_state64_get_lr(context->uc_mcontext->__ss) & ADDRESS_MASK;
    uintptr_t frame = arm_thread_state64_get_fp(context->uc_mcontext->__ss) & ADDRESS_MASK;
#else
    uintptr_t pc = context->uc_mcontext->__ss.__rip;
    uintptr_t caller = 0;
    uintptr_t frame = context->uc_mcontext->__ss.__rbp;
#endif
    int reported = write_frame(file, pc) ? 1 : 0;
    uintptr_t values[2] = {0, 0};
    bool has_frame = read_frame(frame, values);

    // A system function without a stack frame, such as objc_msgSend, keeps its caller only in the
    // link register. Inside Solvr's own code the register can hold an earlier call instead.
    if (reported == 0 && caller != (values[1] & ADDRESS_MASK) && write_frame(file, caller)) {
        reported++;
    }
    for (int walked = 0; has_frame && walked < MAX_WALKED_FRAMES && reported < MAX_REPORTED_FRAMES; walked++) {
        if (write_frame(file, values[1] & ADDRESS_MASK)) {
            reported++;
        }
        // The stack grows down, so a caller's frame is always at a higher address.
        if (values[0] <= frame) {
            return;
        }
        frame = values[0];
        has_frame = read_frame(frame, values);
    }
}

static void restore_previous_actions(void) {
    for (size_t index = 0; index < SIGNAL_COUNT; index++) {
        sigaction(crash_signals[index].number, &previous_actions[index], NULL);
    }
}

static void handle_crash(int number, siginfo_t *info __unused, void *context) {
    if (atomic_flag_test_and_set(&has_crashed)) {
        // Another thread is writing its crash, and the process ends when that thread is done.
        for (;;) {
            pause();
        }
    }
    int file = open(record_path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR);
    if (file >= 0) {
        write_text(file, record_header);
        for (size_t index = 0; index < SIGNAL_COUNT; index++) {
            if (crash_signals[index].number == number) {
                write_text(file, crash_signals[index].name);
                write_text(file, "\n");
            }
        }
        write_stack(file, context);
        close(file);
    }
    restore_previous_actions();
    // A signal that another process sent does not repeat on return, and macOS gives it the same
    // siginfo as a fault, so every signal is sent again. It stays blocked until the handler returns.
    raise(number);
}

void crash_signals_add_module(const char *name) {
    for (uint32_t index = 0; index < _dyld_image_count() && module_count < MAX_MODULES; index++) {
        const char *path = _dyld_get_image_name(index);
        const struct mach_header_64 *image = (const struct mach_header_64 *)_dyld_get_image_header(index);
        if (path == NULL || image == NULL) {
            continue;
        }
        const char *separator = strrchr(path, '/');
        if (strcmp(separator == NULL ? path : separator + 1, name) != 0 ||
            module_containing((uintptr_t)image) != NULL) {
            continue;
        }
        module_t module = {.base = (uintptr_t)image};
        if (getsegmentdata(image, "__TEXT", &module.size) == NULL ||
            strlcpy(module.name, name, sizeof(module.name)) >= sizeof(module.name)) {
            continue;
        }
        modules[module_count++] = module;
    }
}

void crash_signals_start(const char *path, const char *header) {
    if (is_started || strlcpy(record_path, path, sizeof(record_path)) >= sizeof(record_path) ||
        strlcpy(record_header, header, sizeof(record_header)) >= sizeof(record_header)) {
        return;
    }
    is_started = true;

    // A stack overflow leaves no room for the handler. macOS keeps an alternate stack per thread,
    // so this covers only the thread that starts the capture.
    stack_t stack = {.ss_sp = alternate_stack, .ss_size = sizeof(alternate_stack), .ss_flags = 0};
    sigaltstack(&stack, NULL);

    struct sigaction action = {0};
    action.sa_sigaction = handle_crash;
    action.sa_flags = SA_SIGINFO | SA_ONSTACK;
    sigfillset(&action.sa_mask);
    // Every previous action is known before the first handler that restores them is installed.
    for (size_t index = 0; index < SIGNAL_COUNT; index++) {
        sigaction(crash_signals[index].number, NULL, &previous_actions[index]);
    }
    for (size_t index = 0; index < SIGNAL_COUNT; index++) {
        sigaction(crash_signals[index].number, &action, NULL);
    }
}

void crash_signals_stop(void) {
    if (!is_started) {
        return;
    }
    restore_previous_actions();
    is_started = false;
}
