#ifndef CrashSignals_h
#define CrashSignals_h

/// Registers a loaded image, named by its file name, whose frames a crash record can contain.
/// Call it before `crash_signals_start`.
void crash_signals_add_module(const char *_Nonnull name);

/// Records the next crash of this process in a new file at `path`: `header`, one line with the
/// signal name, and one line with the module and offset of each frame, from the crash outward.
/// The process still ends with the original signal.
void crash_signals_start(const char *_Nonnull path, const char *_Nonnull header);

void crash_signals_stop(void);

#endif
