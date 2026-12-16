/* Native multicall launcher. No cmd.exe or PowerShell argument expansion. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <shellapi.h>
#include <stdio.h>
#include <wchar.h>
#define CAPACITY 32768
static WCHAR line[CAPACITY];
static size_t used;
static int put(WCHAR c) {
    if (used + 1 >= CAPACITY) return 0;
    line[used++] = c;
    line[used] = 0;
    return 1;
}
static int slashes(size_t n) {
    while (n--) if (!put(L'\\')) return 0;
    return 1;
}
static int quoted(const WCHAR *text) {
    if (used && !put(L' ')) return 0;
    if (!put(L'"')) return 0;
    for (;;) {
        size_t n = 0;
        while (*text == L'\\') { ++n; ++text; }
        if (!*text) return slashes(2 * n) && put(L'"');
        if (*text == L'"') {
            if (!slashes(2 * n + 1) || !put(*text++)) return 0;
        } else {
            if (!slashes(n) || !put(*text++)) return 0;
        }
    }
}
static BOOL WINAPI control(DWORD event) {
    /* The child receives the same console Ctrl-C and handles it itself. */
    return event == CTRL_C_EVENT || event == CTRL_BREAK_EVENT;
}
int main(void) {
    WCHAR program[CAPACITY], name[128];
    DWORD length = GetModuleFileNameW(NULL, program, CAPACITY);
    WCHAR *base = wcsrchr(program, L'\\');
    if (!length || length >= CAPACITY || !base) return 125;
    ++base;
    if (wcslen(base) >= 128) return 125;
    wcscpy(name, base);
    WCHAR *dot = wcsrchr(name, L'.');
    if (dot) *dot = 0;
    for (WCHAR *p = name; *p; ++p)
        if (*p >= L'A' && *p <= L'Z') *p += L'a' - L'A';
    if (!_wcsicmp(name, L"dir")) wcscpy(name, L"ls");
    if ((size_t)(base - program) + wcslen(L"coreutils.exe") >= CAPACITY)
        return 125;
    wcscpy(base, L"coreutils.exe");
    int count;
    WCHAR **arguments = CommandLineToArgvW(GetCommandLineW(), &count);
    if (!arguments) return 125;
    int ok = quoted(program) && quoted(name);
    for (int i = 1; ok && i < count; i++) ok = quoted(arguments[i]);
    LocalFree(arguments);
    if (!ok) { fputs("coreutils: command line too long\n", stderr); return 125; }
    HANDLE job = CreateJobObjectW(NULL, NULL);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits = {0};
    limits.BasicLimitInformation.LimitFlags = JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if (!job || !SetInformationJobObject(job, JobObjectExtendedLimitInformation,
                                        &limits, sizeof(limits))) return 125;
    SetConsoleCtrlHandler(control, TRUE);
    STARTUPINFOW startup = {0};
    PROCESS_INFORMATION child = {0};
    startup.cb = sizeof(startup);
    startup.dwFlags = STARTF_USESTDHANDLES;
    startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
    startup.hStdOutput = GetStdHandle(STD_OUTPUT_HANDLE);
    startup.hStdError = GetStdHandle(STD_ERROR_HANDLE);
    if (!CreateProcessW(program, line, NULL, NULL, TRUE, CREATE_SUSPENDED,
                        NULL, NULL, &startup, &child)) {
        fprintf(stderr, "coreutils: cannot start tool (Windows error %lu)\n", GetLastError());
        CloseHandle(job);
        return 126;
    }
    if (!AssignProcessToJobObject(job, child.hProcess)) {
        TerminateProcess(child.hProcess, 125);
        CloseHandle(child.hThread); CloseHandle(child.hProcess); CloseHandle(job);
        return 125;
    }
    if (ResumeThread(child.hThread) == (DWORD)-1) {
        CloseHandle(child.hThread); CloseHandle(child.hProcess); CloseHandle(job);
        return 125;
    }
    DWORD status = 125;
    if (WaitForSingleObject(child.hProcess, INFINITE) == WAIT_OBJECT_0)
        GetExitCodeProcess(child.hProcess, &status);
    CloseHandle(child.hThread); CloseHandle(child.hProcess); CloseHandle(job);
    ExitProcess(status);
}
