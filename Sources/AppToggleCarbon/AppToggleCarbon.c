#include "AppToggleCarbon.h"
#include <Carbon/Carbon.h>

// These SDK-declared APIs are deprecated but supported in C, not directly importable in Swift.
int32_t AppToggleActivateProcess(int32_t pid) {
    ProcessSerialNumber process = {0, 0};
    OSStatus result = GetProcessForPID((pid_t)pid, &process);
    if (result != noErr) return result;
    return SetFrontProcess(&process);
}
