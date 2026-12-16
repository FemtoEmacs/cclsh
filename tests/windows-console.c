/* Real console regression: type keys and inspect screen/cursor, not a pipe. */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdio.h>
#include <wchar.h>
static HANDLE input, output;
static PROCESS_INFORMATION child;
static WCHAR screen[80 * 40 + 1];
static void snapshot(void) {
    DWORD n = 0;
    COORD origin = {0, 0};
    if (!ReadConsoleOutputCharacterW(output, screen, 80 * 40, origin, &n)) n = 0;
    screen[n] = 0;
}
static void fail(const char *message) {
    snapshot();
    char text[16000];
    WideCharToMultiByte(CP_UTF8, 0, screen, -1, text, sizeof(text), NULL, NULL);
    fprintf(stderr, "FAIL Windows console: %s (error %lu)\n%s\n",
            message, GetLastError(), text);
    if (child.hProcess) TerminateProcess(child.hProcess, 1);
    ExitProcess(1);
}
static void wait_text(const WCHAR *text) {
    DWORD deadline = GetTickCount() + 15000;
    do {
        snapshot();
        if (wcsstr(screen, text)) return;
        if (WaitForSingleObject(child.hProcess, 0) == WAIT_OBJECT_0)
            fail("shell exited while waiting for output");
        Sleep(20);
    } while ((LONG)(deadline - GetTickCount()) > 0);
    fail("expected screen text did not appear");
}
static void key(WCHAR c) {
    INPUT_RECORD events[2] = {0};
    for (int i = 0; i < 2; ++i) {
        events[i].EventType = KEY_EVENT;
        events[i].Event.KeyEvent.bKeyDown = i == 0;
        events[i].Event.KeyEvent.wRepeatCount = 1;
        events[i].Event.KeyEvent.uChar.UnicodeChar = c;
        events[i].Event.KeyEvent.wVirtualKeyCode = c == L'\r' ? VK_RETURN : 0;
    }
    DWORD n;
    if (!WriteConsoleInputW(input, events, 2, &n) || n != 2) fail("send key");
}
int main(int argc, char **argv) {
    if (argc != 2 && argc != 3) return 2;
    WCHAR path[4096], command[4200];
    MultiByteToWideChar(CP_UTF8, 0, argv[1], -1, path, 4096);
    swprintf(command, 4200, L"\"%ls\"", path);
    FreeConsole();
    if (!AllocConsole()) fail("allocate console");
    input = GetStdHandle(STD_INPUT_HANDLE);
    output = GetStdHandle(STD_OUTPUT_HANDLE);
    COORD size = {80, 40};
    SMALL_RECT window = {0, 0, 79, 24};
    SetConsoleWindowInfo(output, TRUE, &window);
    if (!SetConsoleScreenBufferSize(output, size)) fail("set geometry");
    SetEnvironmentVariableW(L"CCLSH_SAFE", L"1");
    SetEnvironmentVariableW(L"CCLSH_CONSOLE", argc == 3 ? L"basic" : L"vt");
    STARTUPINFOW startup = {0};
    startup.cb = sizeof(startup);
    if (!CreateProcessW(path, command, NULL, NULL, TRUE, 0,
                        NULL, NULL, &startup, &child)) fail("launch shell");
    wait_text(L"(CCLSH-USER)");
    Sleep(300);
    CONSOLE_SCREEN_BUFFER_INFO before, after;
    if (!GetConsoleScreenBufferInfo(output, &before)) fail("initial cursor");
    /* Basic mode must retain prompt colours while avoiding cursor redraw. */
    snapshot();
    const WCHAR *prompt = wcsstr(screen, L"(CCLSH-USER)");
    WORD attributes[12];
    DWORD read_attributes;
    DWORD offset = (DWORD)(prompt - screen);
    COORD start = {(SHORT)(offset % 80), (SHORT)(offset / 80)};
    if (!ReadConsoleOutputAttribute(output, attributes, 12, start, &read_attributes)
        || read_attributes != 12) fail("read prompt colours");
    if ((attributes[1] & 15) == (before.wAttributes & 15))
        fail("prompt package lost its colour");
    const WCHAR *expression = L"(* 3 4 5)";
    for (const WCHAR *p = expression; *p; ++p) {
        key(*p);
        Sleep(100);
        if (!GetConsoleScreenBufferInfo(output, &after)) fail("typing cursor");
        if (after.dwCursorPosition.Y != before.dwCursorPosition.Y)
            fail("typing a short expression moved to another row");
    }
    key(L'\r');
    wait_text(L"60");
    /* Exit through the shell so console restoration is exercised too. */
    const WCHAR *quit = L"exit\r";
    for (const WCHAR *p = quit; *p; ++p) key(*p);
    if (WaitForSingleObject(child.hProcess, 10000) != WAIT_OBJECT_0)
        fail("exit did not finish");
    CloseHandle(child.hThread);
    CloseHandle(child.hProcess);
    puts("PASS Windows console: coloured prompt, stable typing, Lisp prints 60");
    return 0;
}
