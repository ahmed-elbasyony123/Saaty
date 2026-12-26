#include "saaty_single_instance.h"

#include <windows.h>

#include "app_links/app_links_plugin_c_api.h"

namespace saaty {
namespace {

// Flutter's Windows runner registers its top-level window class under this
// name (windows/runner/win32_window.cpp). app_links looks a running instance
// up the same way, so the two must stay in sync.
constexpr wchar_t kRunnerWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";

// Per-session, per-user mutex. It is created before the first window exists,
// so a second launch during startup is detected instead of racing the first.
constexpr wchar_t kInstanceMutexName[] =
    L"Local\\Saaty.Desktop.SingleInstance.v1";

// The first instance creates its window shortly after the process starts, so
// wait for it rather than starting a second copy.
constexpr int kWindowWaitAttempts = 50;
constexpr DWORD kWindowWaitIntervalMs = 100;

// Held for the lifetime of the process that owns the single instance.
HANDLE g_instance_mutex = nullptr;

struct WindowSearch {
  HWND window = nullptr;
  DWORD current_pid = 0;
  wchar_t current_exe_path[MAX_PATH] = {};
};

bool QueryProcessExePath(DWORD pid, wchar_t* buffer, DWORD capacity) {
  HANDLE process = ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (process == nullptr) {
    return false;
  }
  DWORD size = capacity;
  const BOOL ok = ::QueryFullProcessImageNameW(process, 0, buffer, &size);
  ::CloseHandle(process);
  return ok != FALSE && size > 0;
}

BOOL CALLBACK FindRunnerWindow(HWND window, LPARAM param) {
  auto* search = reinterpret_cast<WindowSearch*>(param);
  wchar_t class_name[64] = {};
  if (::GetClassNameW(window, class_name, 64) == 0) {
    return TRUE;
  }
  if (::lstrcmpiW(class_name, kRunnerWindowClassName) != 0) {
    return TRUE;
  }
  // Ensure the target window belongs to the exact same executable so another
  // Flutter app or local window cannot intercept forwarded saaty:// links.
  DWORD pid = 0;
  ::GetWindowThreadProcessId(window, &pid);
  if (pid == 0 || pid == search->current_pid) {
    return TRUE;
  }
  if (search->current_exe_path[0] == L'\0') {
    return TRUE;
  }
  wchar_t target_exe_path[MAX_PATH] = {};
  if (!QueryProcessExePath(pid, target_exe_path, MAX_PATH)) {
    return TRUE;
  }
  if (::_wcsicmp(target_exe_path, search->current_exe_path) != 0) {
    return TRUE;
  }
  search->window = window;
  return FALSE;  // Stop enumerating at the first verified match.
}

HWND FindRunningWindow() {
  WindowSearch search;
  search.current_pid = ::GetCurrentProcessId();
  DWORD size = MAX_PATH;
  if (!::QueryFullProcessImageNameW(::GetCurrentProcess(), 0,
                                    search.current_exe_path, &size)) {
    search.current_exe_path[0] = L'\0';
  }
  ::EnumWindows(&FindRunnerWindow, reinterpret_cast<LPARAM>(&search));
  return search.window;
}

// Brings the running window back from minimized or from the tray and gives it
// the foreground. This runs in the process the user just launched, which is
// allowed to hand focus to a window owned by another process.
void RestoreAndFocus(HWND window) {
  if (::IsIconic(window)) {
    ::ShowWindow(window, SW_RESTORE);
  } else {
    // Un-hides a window that Dart parked in the tray.
    ::ShowWindow(window, SW_SHOW);
  }
  ::SetWindowPos(window, HWND_TOP, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
  ::SetForegroundWindow(window);
}

}  // namespace

bool ForwardLaunchToRunningInstance() {
  DWORD mutex_result = ERROR_SUCCESS;
  if (g_instance_mutex == nullptr) {
    g_instance_mutex = ::CreateMutexW(nullptr, FALSE, kInstanceMutexName);
    mutex_result = ::GetLastError();
  }
  const bool another_instance =
      g_instance_mutex != nullptr && mutex_result == ERROR_ALREADY_EXISTS;
  if (!another_instance) {
    // First instance: it keeps the mutex for as long as it runs.
    return false;
  }

  HWND existing = nullptr;
  for (int attempt = 0; attempt < kWindowWaitAttempts && existing == nullptr;
       ++attempt) {
    existing = FindRunningWindow();
    if (existing == nullptr) {
      ::Sleep(kWindowWaitIntervalMs);
    }
  }

  if (existing == nullptr) {
    // Another Saaty is alive but never produced a window. Let this process run
    // so the user still gets one instead of a silent exit.
    return false;
  }

  // Restore first, then hand over the link, so the app is visible by the time
  // it navigates. SendAppLink reads this process' command line, is a no-op
  // when there is no link, and posts it in the encoding the installed
  // app_links Windows plugin expects.
  RestoreAndFocus(existing);
  SendAppLink(existing);
  return true;
}

}  // namespace saaty
